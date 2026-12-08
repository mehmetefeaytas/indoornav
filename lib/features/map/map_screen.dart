/// Harita ekranı (brief §8): kat planı, kat değiştirme, işaretçiler, rota.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_state.dart';
import '../../core/constants/app_constants.dart';
import '../../core/models/models.dart';
import '../qr_scanner/qr_code_sheet.dart';
import '../navigation/navigation_screen.dart';
import '../../shared/widgets/place_logo.dart';
import '../search/search_screen.dart';
import 'location_shapes.dart';
import 'svg_map_data.dart';
import 'widgets/floor_map_view.dart';

/// Kat planı SVG önbelleği.
class FloorMapCache {
  FloorMapCache._();
  static final Map<String, SvgMapData> _cache = {};

  static Future<SvgMapData> loadAsset(String assetPath) async {
    final cached = _cache[assetPath];
    if (cached != null) return cached;
    final text = await rootBundle.loadString(assetPath);
    final data = SvgMapData.parse(text);
    _cache[assetPath] = data;
    return data;
  }
}

class MapScreen extends StatefulWidget {
  final AppState state;

  /// Kabuk (alt sekmeli) içinde gömülüyse kendi geri butonunu gizler.
  final bool embedded;

  const MapScreen({super.key, required this.state, this.embedded = false});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  SvgMapData? _mapData;
  LocationShapes _shapes = LocationShapes.empty;
  bool _is3D = false;

  @override
  void initState() {
    super.initState();
    _loadFloor();
    _loadShapes();
  }

  Future<void> _loadShapes() async {
    final s = await LocationShapes.load();
    if (mounted) setState(() => _shapes = s);
  }

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Veri sonradan yüklendiğinde (floors boş → dolu) ilk katı çiz.
    if (oldWidget.state.currentFloorNo != widget.state.currentFloorNo ||
        (_mapData == null && widget.state.floors.isNotEmpty)) {
      _loadFloor();
    }
  }

  /// Veri hazır değilken `floors` boştur; bu durumda hiçbir şey yükleme.
  Future<void> _loadFloor() async {
    final floors = widget.state.floors;
    if (floors.isEmpty) return;
    final floor = floors.firstWhere(
      (f) => f.levelNo == widget.state.currentFloorNo,
      orElse: () => floors.first,
    );
    final data = await FloorMapCache.loadAsset(floor.mapAsset);
    if (mounted) setState(() => _mapData = data);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    if (s.floors.isEmpty) {
      // Açılışta veri henüz yüklenmemiş (veya yükleme başarısız) — iskelet
      // göstermek yerine boş bir gövde döndür ki uygulama açılabilsin.
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !widget.embedded,
          title: const Text('Kat Planı'),
        ),
        body: Center(
          child: s.loadError != null
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Veri yüklenemedi: ${s.loadError}',
                      textAlign: TextAlign.center),
                )
              : const CircularProgressIndicator(),
        ),
      );
    }
    final floor = s.floors.firstWhere(
      (f) => f.levelNo == s.currentFloorNo,
      orElse: () => s.floors.first,
    );
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: Text('Kat Planı — ${floor.displayName}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search_rounded),
            tooltip: 'Ara',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => SearchScreen(state: s),
            )),
          ),
          if (s.route != null)
            IconButton(
              icon: const Icon(Icons.navigation_rounded),
              tooltip: 'Navigasyon',
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => NavigationScreen(state: s),
              )),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: FloorSelector(
              currentFloorNo: s.currentFloorNo,
              onChanged: (f) {
                s.setFloor(f);
                _loadFloor();
              },
              routeFloors: s.route?.floorSequence.toSet() ?? const {},
            ),
          ),
          SizedBox(
            height: _mapHeight,
            child: _mapData == null
                ? const Center(child: CircularProgressIndicator())
                : FloorMapView(
                    mapData: _mapData!,
                    floorNo: s.currentFloorNo,
                    graph: s.graph,
                    route: s.route,
                    startNode: s.route != null ? s.graph?.nodes[s.route!.nodeIds.first] : null,
                    endNode: s.route != null ? s.graph?.nodes[s.route!.nodeIds.last] : null,
                    userNode: s.userNode,
                    highlightLocationIds: _highlights(),
                    entranceNodes: _entranceNodes(),
                    shapes: _shapes,
                    locationTitles: s.locationTitles,
                    locationPlaceTypes: s.locationPlaceTypes,
                    locationCategories: s.locationCategories,
                    is3D: _is3D,
                    onToggle3D: () => setState(() => _is3D = !_is3D),
                    onTapLocation: (node) => _onTapLocation(node),
                    // Sağdaki kontrol düğmeleri (~52 px) etiketleri kapatmasın.
                    overlayInsets: const EdgeInsets.fromLTRB(6, 6, 56, 52),
                    // 3B matrisi zaten yüksekliğe göre ölçekliyor; üzerine bir
                    // kez daha yakınlaştırmak planı aşırı büyütüyordu.
                    initialZoom: _mapInitialZoom,
                  ),
          ),
          Expanded(
            child: _FloorPlacesStrip(
              state: s,
              onSelect: (node) => _onTapLocation(node),
            ),
          ),
        ],
      ),
    );
  }

  /// Dikey ekranda harita için ayrılan alan.
  ///
  /// Kat planları çok geniş (3500×~900 içerik) olduğundan genişliğe
  /// sığdırılınca ince bir şerit kalır; haritaya gereğinden fazla yer vermek
  /// boş alan üretir. Yüksekliği içerik oranına göre hesaplayıp artan yeri
  /// "bu kattaki yerler" şeridine bırakırız.
  double get _mapHeight {
    final h = MediaQuery.of(context).size.height;
    if (_is3D) {
      // 3B: eğimli plan (cos telafili) harita alanını doldurur.
      return (h * 0.40).clamp(240.0, 380.0).toDouble();
    }
    // 2B: planı 2× yakınlaştırıp haritaya TAM oturtuyoruz; ne üstte ne altta
    // boş gri bant kalır. Kullanıcı yatayda kaydırarak gezer (gerçek harita
    // uygulamalarının davranışı). 1× tam sığdırma ise 3.75:1'lik planda
    // ~100 px'lik okunamaz bir şerit üretiyordu.
    return (_fittedHeight * _baseZoom + 12).clamp(180.0, h * 0.53).toDouble();
  }

  /// 2B varsayılan yakınlaştırma (plan harita alanını tam doldurur).
  static const double _baseZoom = 1.78;

  /// Plan genişliğe sığdırıldığında kaç piksel yüksekliği olur.
  double get _fittedHeight {
    final w = MediaQuery.of(context).size.width;
    final content = _mapData?.contentBounds;
    final aspect = content == null || content.height <= 0
        ? 2.33
        : (content.width / content.height).clamp(1.0, 8.0);
    return w / aspect;
  }

  /// 3B'de temel matris zaten yüksekliğe göre ölçekler; ek yakınlaştırma yok.
  double get _mapInitialZoom => _is3D ? 1.0 : _baseZoom;

  /// Giriş/çıkış noktalarının graf düğümleri (haritada kapı rozeti).
  List<GraphNode> _entranceNodes() {
    final g = widget.state.graph;
    if (g == null) return const [];
    final out = <GraphNode>[];
    for (final e in widget.state.entrances) {
      final n = g.nodes[e.nodeId];
      if (n != null) out.add(n);
    }
    return out;
  }

  Set<String> _highlights() {
    final s = widget.state;
    final out = <String>{};
    for (final p in [s.selectedStart, s.selectedDestination]) {
      if (p != null) out.addAll(p.locationIds);
    }
    return out;
  }

  void _onTapLocation(GraphNode node) {
    final s = widget.state;
    final repoPlace = s.places.where((p) => p.locationIds.contains(node.locationId)).toList();
    final place = repoPlace.isNotEmpty ? repoPlace.first : null;
    final name = place?.name ?? node.name ?? node.locationId ?? 'Konum';
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(_iconFor(node.nodeType), color: const Color(0xFF005AC3)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(name, style: Theme.of(context).textTheme.titleMedium),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                // Konum adı ve katı resmî kat planından gelir. Düğümün
                // "türetilmiş" olması rota bağlantısına ait teknik bir ayrıntı;
                // kullanıcıya gösterilmiyor (rapor/sunumda belgelenmiştir).
                '${node.nodeType.label} · ${floorName(node.floorNo)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              if (place != null) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.flag),
                    label: const Text('Başlangıç olarak seç'),
                    onPressed: () {
                      s.selectStart(place);
                      Navigator.of(context).pop();
                    },
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.place),
                    label: const Text('Hedef olarak seç'),
                    onPressed: () {
                      s.selectDestination(place);
                      Navigator.of(context).pop();
                    },
                  ),
                ),
              ],
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.qr_code),
                  label: const Text('QR kodunu göster'),
                  onPressed: () {
                    Navigator.of(context).pop();
                    showQrCodeSheet(context, node: node);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconFor(NodeType t) => switch (t) {
        NodeType.restroom => Icons.wc,
        NodeType.atm => Icons.local_atm,
        NodeType.babyCare => Icons.child_care,
        NodeType.prayerRoom => Icons.mosque,
        NodeType.information => Icons.info_outline,
        NodeType.elevator => Icons.elevator,
        NodeType.escalator => Icons.stairs,
        NodeType.restaurant => Icons.restaurant,
        NodeType.cafe => Icons.local_cafe,
        NodeType.entertainment => Icons.attractions,
        NodeType.market => Icons.shopping_basket,
        _ => Icons.storefront,
      };
}


/// Haritanın altındaki "bu kattaki yerler" şeridi.
///
/// Dikey ekranda harita 3500×1500 oranında olduğu için alt/üst boşluk kalır;
/// bu alanı kattaki mağaza ve hizmetleri listeleyerek değerlendiririz.
class _FloorPlacesStrip extends StatelessWidget {
  final AppState state;
  final void Function(GraphNode node) onSelect;

  const _FloorPlacesStrip({required this.state, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final floor = state.currentFloorNo;
    final nodes = <GraphNode>[];
    final g = state.graph;
    if (g != null) {
      for (final n in g.nodesOnFloor(floor)) {
        if (!n.isLocationNode) continue;
        final title = state.locationTitles[n.locationId] ?? '';
        if (title.isEmpty) continue;
        nodes.add(n);
      }
    }
    nodes.sort((a, b) {
      final ta = state.locationTitles[a.locationId] ?? '';
      final tb = state.locationTitles[b.locationId] ?? '';
      return ta.toLowerCase().compareTo(tb.toLowerCase());
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(
            children: [
              const Icon(Icons.storefront_rounded, size: 16, color: Color(0xFF546E7A)),
              const SizedBox(width: 6),
              Text(
                '${floorName(floor)} · ${nodes.length} yer',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              Text(
                'dokunarak seç',
                style: TextStyle(fontSize: 10.5, color: Colors.black.withValues(alpha: 0.38)),
              ),
            ],
          ),
        ),
        Expanded(
          child: nodes.isEmpty
              ? const Center(
                  child: Text('Bu katta kayıtlı yer yok',
                      style: TextStyle(fontSize: 12, color: Color(0xFF9AA7B6))),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  itemCount: nodes.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, i) {
                    final n = nodes[i];
                    final loc = n.locationId ?? '';
                    final title = state.locationTitles[loc] ?? '';
                    final placeId = _placeIdOf(n);
                    final type = state.locationPlaceTypes[loc] ?? PlaceType.store;
                    final cat = state.locationCategories[loc] ?? '';
                    return Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => onSelect(n),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          child: Row(
                            children: [
                              PlaceLogo(
                                type: type,
                                name: title,
                                logoPath: placeId == null ? null : state.logos.pathFor(placeId),
                                size: 32,
                                radius: 8,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 12, fontWeight: FontWeight.w700),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      cat.isEmpty ? type.label : cat,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 10, color: Color(0xFF9AA7B6)),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded,
                                  size: 18, color: Color(0xFFB0BEC5)),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  String? _placeIdOf(GraphNode n) {
    for (final p in state.places) {
      if (p.locationIds.contains(n.locationId)) return p.placeId;
    }
    return null;
  }
}
