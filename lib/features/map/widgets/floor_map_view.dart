/// Etkileşimli kat planı görünümü: InteractiveViewer + CustomPaint.
/// Yakınlaştırma, sürükleme, çift dokunuşla zoom, rota odaklama, 3B eğim ve
/// kullanıcı konumu nabzı (brief §8).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/models/models.dart';
import '../../navigation/models/route_models.dart';
import '../floor_map_overlay.dart';
import '../floor_map_painter.dart';
import '../location_shapes.dart';
import '../map_palette.dart';
import '../svg_map_data.dart';

class FloorMapView extends StatefulWidget {
  final SvgMapData mapData;
  final int floorNo;
  final NavGraph? graph;
  final RouteResult? route;
  final GraphNode? startNode;
  final GraphNode? endNode;
  final GraphNode? userNode;
  final Set<String> highlightLocationIds;
  final LocationShapes shapes;
  final Map<String, String> locationTitles;
  final Map<String, PlaceType> locationPlaceTypes;
  final Map<String, String> locationCategories;
  final void Function(GraphNode locationNode)? onTapLocation;

  /// Haritada kapı rozetiyle gösterilecek giriş/çıkış düğümleri.
  final List<GraphNode> entranceNodes;
  final bool is3D;
  final VoidCallback? onToggle3D;

  /// Navigasyon adımı odağı: token değiştiğinde harita bu SVG noktasına
  /// (ya da verilmişse `focusBounds` dikdörtgenine) yakınlaşır.
  final Offset? focusPoint;
  final Rect? focusBounds;
  final int focusToken;

  /// Odak noktasının ekran yüksekliğine göre oranı (0..1). Navigasyonda
  /// üst bar ile talimat kartı arasındaki görünür banda ortalamak için.
  final double visibleCenterY;

  /// Etiket / ölçek / kuzey için güvenli alan (üst bar + talimat kartı).
  final EdgeInsets overlayInsets;

  /// Zoom/odak düğmelerinin alttan payı (navigasyonda talimat kartı).
  final double controlsBottom;

  /// "2B/3B" rozeti gösterilsin mi (navigasyonda üst bar düğmesi yeterli).
  final bool showModeBadge;

  /// Odak verilmediğinde uygulanan başlangıç yakınlaştırması. Plan çok basık
  /// olduğu için 1.0'da ekranın yarısı boş kalıyordu.
  final double initialZoom;
  final double routeProgress;
  final Offset? activePoint;

  /// Navigasyonda başlangıç pini ("A") çizilmez; yol tarifi okunaklı kalsın.
  final bool showStartMarker;
  final int? activeFloor;

  const FloorMapView({
    super.key,
    required this.mapData,
    required this.floorNo,
    this.graph,
    this.route,
    this.startNode,
    this.endNode,
    this.userNode,
    this.highlightLocationIds = const {},
    this.shapes = LocationShapes.empty,
    this.locationTitles = const {},
    this.locationPlaceTypes = const {},
    this.locationCategories = const {},
    this.onTapLocation,
    this.entranceNodes = const [],
    this.is3D = false,
    this.onToggle3D,
    this.focusPoint,
    this.focusBounds,
    this.focusToken = 0,
    this.visibleCenterY = 0.5,
    this.overlayInsets = const EdgeInsets.all(6),
    this.controlsBottom = 10,
    this.showModeBadge = true,
    this.initialZoom = 1.0,
    this.routeProgress = 1,
    this.activePoint,
    this.showStartMarker = true,
    this.activeFloor,
  });

  @override
  State<FloorMapView> createState() => _FloorMapViewState();
}

class _FloorMapViewState extends State<FloorMapView> with TickerProviderStateMixin {
  final TransformationController _controller = TransformationController();
  late final AnimationController _pulse;
  late final AnimationController _zoomAnim;
  Matrix4? _animFrom;
  Matrix4? _animTo;
  double _zoom = 1;
  double get _tilt => widget.is3D ? 0.34 : 0;
  Size _childSize = Size.zero;
  Offset? _doubleTapPos;
  bool _initialFocusApplied = false;
  double _lastFocusTilt = -1;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));
    _zoomAnim = AnimationController(vsync: this, duration: const Duration(milliseconds: 280))
      ..addListener(_onZoomTick);
    _controller.addListener(_onTransform);
    _syncPulse();
    // İlk odak, ilk kare ÇİZİLMEDEN uygulanır (build içinde); aksi hâlde
    // ekran bir kare boyunca "sığdırılmış" ince şerit görünür.
  }

  @override
  void didUpdateWidget(covariant FloorMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userNode != widget.userNode) _syncPulse();
    if (oldWidget.activePoint != widget.activePoint) _syncPulse();
    // 2B/3B geçişinde odak, build içinde (aşağıda) yeni eğimle yeniden
    // kurulur. Burada post-frame kullanmak, art arda geçişlerde eski
    // `widget` değerini okuyup yanlış ölçek uygulanmasına yol açıyordu.
    if (oldWidget.focusToken != widget.focusToken ||
        (oldWidget.focusBounds != widget.focusBounds && widget.focusBounds != null)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _applyFocus();
      });
    }
  }

  /// Nabız yalnızca kullanıcı konumu varken çalışır (pil + test dostu).
  void _syncPulse() {
    final hasUser = widget.userNode != null || widget.activePoint != null;
    if (hasUser && !_pulse.isAnimating) {
      _pulse.repeat();
    } else if (!hasUser && _pulse.isAnimating) {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTransform);
    _controller.dispose();
    _pulse.dispose();
    _zoomAnim.dispose();
    super.dispose();
  }

  void _onZoomTick() {
    final from = _animFrom;
    final to = _animTo;
    if (from == null || to == null) return;
    final t = Curves.easeOutCubic.transform(_zoomAnim.value);
    _controller.value = Matrix4Tween(begin: from, end: to).transform(t);
  }

  /// build sırasında matris atanırken dinleyicinin setState çağırmasını
  /// engeller (kamera ilk karede doğru konumda başlasın).
  bool _suppressTransformRebuild = false;

  void _onTransform() {
    final z = FloorMapPainter.matrixScale(_controller.value);
    if ((z - _zoom).abs() > 0.01) {
      if (_suppressTransformRebuild) {
        _zoom = z;
        return;
      }
      setState(() => _zoom = z);
    }
  }

  void _animateTo(Matrix4 target) {
    _animFrom = _controller.value.clone();
    _animTo = target;
    _zoomAnim.forward(from: 0);
  }

  void _handleDoubleTap() {
    final p = _doubleTapPos;
    if (p == null) return;
    final current = _zoom;
    final target = current < 1.4 ? 3.0 : 1.0;
    final factor = target / current;
    final m = _controller.value.clone()
      ..translateByDouble(p.dx, p.dy, 0, 1)
      ..scaleByDouble(factor, factor, 1, 1)
      ..translateByDouble(-p.dx, -p.dy, 0, 1);
    _animateTo(m);
  }

  Matrix4 _zoomAtCenter(double factor) {
    final c = _childSize.center(Offset.zero);
    final m = _controller.value.clone()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(factor, factor, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
    return m;
  }

  /// Rotanın bu kattaki kesimini kadraja sığdırır (bağlam için geniş açı).
  void focusRoute() {
    final r = widget.route;
    if (r == null || _childSize == Size.zero) return;
    final pts = r.polylineOnFloor(widget.floorNo, widget.graph ?? NavGraph.empty());
    final rect = _boundsOf(pts);
    _focusRect(rect, maxScale: 2.2, coverage: 0.9, anchorY: 0.5);
  }

  void _applyFocus({bool initial = false, bool instant = false}) {
    _lastFocusTilt = _tilt;
    final b = widget.focusBounds;
    if (b != null) {
      // Adım bandı çok genişse (uzun koridor) tümünü kadraja sığdırmak
      // haritayı ince bir şeride indiriyor. Bu yüzden görünür alanı sabit
      // bir yarıçapa sınırlıyoruz: kullanıcı yakın çevresini ve rotanın
      // yönünü net görür (navigasyon uygulamalarının standardı).
      const spanSvg = 900.0; // ≈ 150 m görünür genişlik
      final baseScale = FloorMapPainter.matrixScale(
          FloorMapPainter.matrixFor(_childSize, widget.mapData, tilt: _tilt));
      final maxChildW = _childSize.width * 0.9;
      final rect = b.width * baseScale <= maxChildW
          ? b
          : Rect.fromCenter(center: b.center, width: spanSvg, height: spanSvg * 0.62);
      // Not: 3B'de temel matris zaten çok daha büyük (yükseklik doldurulur),
      // bu yüzden gereken ek yakınlaştırma kendiliğinden küçük çıkar. Ekstra
      // özel durum gerekmez; tek formül iki modda da doğru sonucu verir.
      _focusRect(rect,
          // Odak alanı artık "önümüzdeki ~73 m'lik koridor" olduğu için
          // ölçek sınırı yalnızca çok kısa adımlarda devreye giriyor.
          // 5.0 ölçekte görünür genişlik ≈105 m: yön de devam da okunur.
          maxScale: initial ? 4.8 : 5.0,
          coverage: 0.96,
          anchorY: widget.visibleCenterY,
          instant: instant || initial);
      return;
    }
    final p = widget.focusPoint;
    if (p != null) {
      // Tek nokta: yakın çevresini makul ölçekte göster.
      _focusRect(Rect.fromCenter(center: p, width: 420, height: 300),
          maxScale: initial ? 4.8 : 5.2,
          coverage: 0.85,
          anchorY: widget.visibleCenterY,
          instant: instant);
      return;
    }
    if (initial && widget.initialZoom != 1.0) {
      // Varsayılan görünüm: planı hafifçe büyüt ve dikeyde ortala.
      // (Basık AVM planında 1.0'da üstte/altta boş bant kalıyordu.)
      final m = _zoomAtCenter(widget.initialZoom);
      _zoomAnim.stop();
      _suppressTransformRebuild = true;
      _controller.value = m;
      _suppressTransformRebuild = false;
      _zoom = widget.initialZoom;
    }
  }

  /// SVG dikdörtgenini, haritanın görünür alanına `coverage` oranında
  /// sığdıracak şekilde kamera taşır.
  void _focusRect(
    Rect? svgRect, {
    double maxScale = 3.1,
    double minScale = 1.0,
    double coverage = 0.82,
    double anchorY = 0.55,
    bool instant = false,
  }) {
    if (_childSize == Size.zero) return;
    if (svgRect == null) {
      _animateTo(Matrix4.identity());
      return;
    }
    final matrix = FloorMapPainter.matrixFor(_childSize, widget.mapData, tilt: _tilt);
    final topLeft = MatrixUtils.transformPoint(matrix, svgRect.topLeft);
    final bottomRight = MatrixUtils.transformPoint(matrix, svgRect.bottomRight);
    final childRect = Rect.fromPoints(topLeft, bottomRight);
    if (childRect.width < 1 || childRect.height < 1) return;
    final sx = _childSize.width * coverage / childRect.width;
    final sy = _childSize.height * coverage * 0.8 / childRect.height;
    final scale = math.min(sx, sy).clamp(minScale, maxScale);
    final center = childRect.center;
    // Odak noktası ekranın altına doğru yerleşir; böylece gidilecek yön
    // (rotanın devamı) üstte görünür kalır.
    final anchor = Offset(_childSize.width / 2, _childSize.height * anchorY);
    final m = Matrix4.identity()
      ..translateByDouble(anchor.dx, anchor.dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-center.dx, -center.dy, 0, 1);
    if (instant) {
      // İlk kare: animasyonsuz uygula. Aksi hâlde ekran bir süre
      // "sığdırılmış" (ince şerit) görünür.
      _zoomAnim.stop();
      _suppressTransformRebuild = true;
      _controller.value = m;
      _suppressTransformRebuild = false;
      _zoom = FloorMapPainter.matrixScale(m);
    } else {
      _animateTo(m);
    }
  }

  static Rect? _boundsOf(List<Offset> pts) {
    if (pts.isEmpty) return null;
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final p in pts) {
      minX = math.min(minX, p.dx);
      minY = math.min(minY, p.dy);
      maxX = math.max(maxX, p.dx);
      maxY = math.max(maxY, p.dy);
    }
    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  void _handleTap(Offset local) {
    final onTap = widget.onTapLocation;
    if (onTap == null) return;
    // `local` ZATEN InteractiveViewer'ın çocuk uzayında (parmak olayı
    // transform'dan geçirilerek geliyor). Bu yüzden yalnızca SVG→çocuk
    // matrisinin tersi uygulanır. Eskiden burada `_controller` bir kez daha
    // çarpılıyordu; yakınlaştırma/kaydırma iki kez ters çevrilip dokunuş
    // kayıyordu (mağaza kutusuna basınca yanlış yer/boşluk açılıyordu).
    final svgPoint = FloorMapPainter.screenToSvg(
      _childSize,
      widget.mapData,
      local,
      tilt: _tilt,
    );

    // 1) Haritadaki mağaza kutusu (taban poligonu) doğrudan isabet edildiyse
    //    adı gösterilir. Düğüm noktasına 70 birim yakınlık aramak, büyük
    //    mağazaların ortasına dokununca hiçbir şey açmamasına yol açıyordu.
    final shape = _shapeAt(svgPoint);
    if (shape != null) {
      onTap(_nodeForShape(shape));
      return;
    }

    // 2) Boşluğa/koridora dokunuldu: en yakın konum düğümü.
    final graph = widget.graph;
    if (graph == null) return;
    GraphNode? best;
    var bestD = 90.0;
    for (final n in graph.nodesOnFloor(widget.floorNo)) {
      if (!n.isLocationNode) continue;
      final d = (Offset(n.x, n.y) - svgPoint).distance;
      if (d < bestD) {
        bestD = d;
        best = n;
      }
    }
    if (best != null) onTap(best);
  }

  /// Dokunulan noktanın içinde kaldığı en küçük konum poligonu; hiçbirinin
  /// içinde değilse kenarına yeterince yakın olan en yakın poligon.
  ///
  /// Tolerans şart: mağaza kutuları 3500×1500'lik SVG'de 20–60 birim
  /// genişliğinde olabiliyor ve kullanıcı parmağıyla kenarı ıskalıyor.
  /// 1 mantıksal piksel ~1,8 SVG birimine denk geldiğinden 40 birim
  /// yaklaşık 22 px'lik bir dokunma payı demektir.
  static const double _shapeTolerance = 40;

  LocationShape? _shapeAt(Offset p) {
    LocationShape? inside;
    var insideArea = double.infinity;
    LocationShape? near;
    var nearDist = _shapeTolerance;

    for (final s in widget.shapes.onFloor(widget.floorNo)) {
      final b = s.bounds;
      if (!b.inflate(_shapeTolerance + 2).contains(p)) continue;
      final area = b.width * b.height;
      if (_pointInPolygon(p, s.points)) {
        if (area < insideArea) {
          inside = s;
          insideArea = area;
        }
      } else {
        final d = _distanceToPolygon(p, s.points);
        if (d < nearDist) {
          nearDist = d;
          near = s;
        }
      }
    }
    return inside ?? near;
  }

  /// Noktanın poligon kenarlarına en kısa uzaklığı.
  static double _distanceToPolygon(Offset p, List<Offset> pts) {
    var best = double.infinity;
    for (var i = 0, j = pts.length - 1; i < pts.length; j = i++) {
      final d = _distanceToSegment(p, pts[j], pts[i]);
      if (d < best) best = d;
    }
    return best;
  }

  static double _distanceToSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (len2 == 0) return (p - a).distance;
    var t = ((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / len2;
    t = t.clamp(0.0, 1.0);
    return (p - Offset(a.dx + ab.dx * t, a.dy + ab.dy * t)).distance;
  }

  static bool _pointInPolygon(Offset p, List<Offset> pts) {
    var inside = false;
    for (var i = 0, j = pts.length - 1; i < pts.length; j = i++) {
      final a = pts[i];
      final b = pts[j];
      if ((a.dy > p.dy) != (b.dy > p.dy) &&
          p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) {
        inside = !inside;
      }
    }
    return inside;
  }

  /// Poligonu temsil eden düğüm: varsa gerçek graf düğümü, yoksa poligonun
  /// merkezinden türetilmiş bir düğüm (rota seçimi yine mağaza üzerinden
  /// yapılır, bu düğüm yalnızca ad/kat bilgisini taşır).
  GraphNode _nodeForShape(LocationShape s) {
    final graph = widget.graph;
    if (graph != null) {
      for (final n in graph.nodesOnFloor(s.floorNo)) {
        if (n.locationId == s.locationId) return n;
      }
    }
    final c = s.center;
    return GraphNode(
      nodeId: 'shape_${s.locationId}',
      floorNo: s.floorNo,
      x: c.dx,
      y: c.dy,
      nodeType: NodeType.parse(s.placeType ?? 'STORE'),
      locationId: s.locationId,
      name: widget.locationTitles[s.locationId],
      verificationStatus: 'derived',
    );
  }

  List<Widget> _controls({bool dense = false}) {
    final gap = SizedBox(height: dense ? 5 : 8);
    return [
      _MapButton(
        icon: Icons.add,
        tooltip: 'Yakınlaştır',
        dense: dense,
        onTap: () => _animateTo(_zoomAtCenter(1.6)),
      ),
      gap,
      _MapButton(
        icon: Icons.remove,
        tooltip: 'Uzaklaştır',
        dense: dense,
        onTap: () => _animateTo(_zoomAtCenter(1 / 1.6)),
      ),
      gap,
      if (widget.route != null) ...[
        _MapButton(
          icon: Icons.center_focus_strong,
          tooltip: 'Rotaya odaklan',
          dense: dense,
          onTap: focusRoute,
        ),
        gap,
      ],
      if (widget.onToggle3D != null)
        _MapButton(
          icon: widget.is3D ? Icons.layers_rounded : Icons.layers_outlined,
          tooltip: widget.is3D ? '2B görünüm' : '3B görünüm',
          active: widget.is3D,
          dense: dense,
          onTap: widget.onToggle3D!,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        _childSize = size;
        if (size != Size.zero && (!_initialFocusApplied || _lastFocusTilt != _tilt)) {
          final firstTime = !_initialFocusApplied;
          _initialFocusApplied = true;
          // İlk kurulum ve mod geçişi: animasyonsuz, anında.
          _applyFocus(initial: firstTime, instant: true);
        }
        return Stack(
          children: [
            const Positioned.fill(
              child: ColoredBox(color: Color(0xFFE9EEF5)),
            ),
            Positioned.fill(
              child: InteractiveViewer(
                transformationController: _controller,
                maxScale: 8,
                minScale: 0.5,
                boundaryMargin: const EdgeInsets.all(240),
                child: SizedBox(
                  width: size.width,
                  height: size.height,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (d) => _handleTap(d.localPosition),
                    onDoubleTapDown: (d) => _doubleTapPos = d.localPosition,
                    onDoubleTap: _handleDoubleTap,
                    child: CustomPaint(
                      size: size,
                      painter: FloorMapPainter(
                        mapData: widget.mapData,
                        floorNo: widget.floorNo,
                        graph: widget.graph,
                        route: widget.route,
                        startNode: widget.startNode,
                        highlightLocationIds: widget.highlightLocationIds,
                        shapes: widget.shapes,
                        locationPlaceTypes: widget.locationPlaceTypes,
                        locationCategories: widget.locationCategories,
                        zoom: _zoom,
                        tilt: _tilt,
                        showStartMarker: widget.showStartMarker,
                        routeProgress: widget.routeProgress,
                        // Geçilen kesim, konumun kendisinden belirlenir;
                        // tüm-rota oranı tek kat için yanıltıcı.
                        currentPoint: widget.activeFloor == null ||
                                widget.activeFloor == widget.floorNo
                            ? widget.activePoint
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Ekran sabit katman: etiketler, işaretçiler, ölçek, kuzey.
            // Zoom uygulanmaz; bu yüzden yazılar devleşmez ve rota üstüne binmez.
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: Listenable.merge([_controller, _pulse]),
                  builder: (context, _) => CustomPaint(
                    size: size,
                    painter: FloorMapOverlayPainter(
                      mapData: widget.mapData,
                      floorNo: widget.floorNo,
                      matrix: _controller.value.clone() *
                          FloorMapPainter.matrixFor(size, widget.mapData, tilt: _tilt),
                      graph: widget.graph,
                      route: widget.route,
                      startNode: widget.startNode,
                      endNode: widget.endNode,
                      userNode: widget.userNode,
                      activePoint: widget.activePoint,
                      activeFloor: widget.activeFloor,
                      showStartMarker: widget.showStartMarker,
                      pulse: _pulse.value,
                      routeProgress: widget.routeProgress,
                      shapes: widget.shapes,
                      locationTitles: widget.locationTitles,
                      locationPlaceTypes: widget.locationPlaceTypes,
                      locationCategories: widget.locationCategories,
                      highlightLocationIds: widget.highlightLocationIds,
                      entranceNodes: widget.entranceNodes,
                      fontFamily: DefaultTextStyle.of(context).style.fontFamily,
                      insets: widget.overlayInsets,
                      tilt: _tilt,
                    ),
                  ),
                ),
              ),
            ),
            // Kontroller: kısa harita alanında küçük dikey sütun, normalde
            // büyük sütun. Yatay şerit planın üstüne biniyordu.
            Positioned(
              right: 8,
              bottom: widget.controlsBottom,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: _controls(dense: size.height < 260),
              ),
            ),
            if (widget.showModeBadge)
              Positioned(
                left: 10,
                top: 10,
                child: _MapBadge(text: widget.is3D ? '3B' : '2B'),
              ),
          ],
        );
      },
    );
  }
}

class _MapButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  final bool dense;

  const _MapButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? MapPalette.route : Colors.white,
        borderRadius: BorderRadius.circular(10),
        elevation: 2,
        shadowColor: Colors.black26,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: SizedBox(
            width: dense ? 32 : 38,
            height: dense ? 32 : 38,
            child: Icon(icon,
                size: dense ? 17 : 20,
                color: active ? Colors.white : const Color(0xFF37474F)),
          ),
        ),
      ),
    );
  }
}

class _MapBadge extends StatelessWidget {
  final String text;
  const _MapBadge({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE2E6EC)),
      ),
      child: Text(text, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF546E7A))),
    );
  }
}

/// Kat seçici şerit (P1 / Zemin / 1. Kat / 2. Kat).
///
/// ChoiceChip yerine özel bileşen: farklı temalarda (AppBar/SegmentedButton)
/// etiket rengi kaybolmuyor ve rota katmanı rozetini tam kontrol ediyoruz.
class FloorSelector extends StatelessWidget {
  final int currentFloorNo;
  final ValueChanged<int> onChanged;
  final Set<int> routeFloors;

  const FloorSelector({
    super.key,
    required this.currentFloorNo,
    required this.onChanged,
    this.routeFloors = const {},
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: floorDisplayOrder.length,
        separatorBuilder: (_, _) => const SizedBox(width: 7),
        itemBuilder: (context, i) {
          final f = floorDisplayOrder[i];
          final selected = f == currentFloorNo;
          final onRoute = routeFloors.contains(f);
          return Material(
            color: selected ? MapPalette.route : Colors.white,
            borderRadius: BorderRadius.circular(11),
            child: InkWell(
              borderRadius: BorderRadius.circular(11),
              onTap: () => onChanged(f),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 11),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: selected
                        ? MapPalette.route
                        : onRoute
                            ? MapPalette.route.withValues(alpha: 0.45)
                            : const Color(0xFFE0E6EF),
                    width: selected ? 1.4 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onRoute) ...[
                      // Rota katı işareti: dolu nokta (ikon fontuna bağımlı değil,
                      // her ortamda okunur kalır).
                      Container(
                        width: 5,
                        height: 5,
                        margin: const EdgeInsets.only(right: 5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: selected ? Colors.white : MapPalette.route,
                        ),
                      ),
                    ],
                    Text(
                      floorName(f),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : const Color(0xFF37474F),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
