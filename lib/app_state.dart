/// Uygulama genel durumu: graf, seçimler, rota.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'core/constants/app_constants.dart';
import 'core/database/database_service.dart';
import 'core/database/dataset_bundle.dart';
import 'core/database/navigation_repository.dart';
import 'core/models/models.dart';
import 'features/navigation/algorithm/astar.dart';
import 'features/navigation/algorithm/dijkstra.dart';
import 'features/navigation/models/route_models.dart';
import 'shared/widgets/place_logo.dart';

/// Rota uç noktası: mağaza (Place), giriş/çıkış (Entrance) veya QR ile
/// belirlenen serbest düğüm. Tek tip üzerinden seçim yapılırsa başlangıç ve
/// hedef alanları aynı kurallarla çözümlenir.
class RouteEndpoint {
  final String key;
  final String name;
  final String subtitle;
  final String nodeId;
  final List<String> locationIds;
  final Place? place;
  final Entrance? entrance;
  final GraphNode? node;

  const RouteEndpoint({
    required this.key,
    required this.name,
    required this.subtitle,
    required this.nodeId,
    this.locationIds = const [],
    this.place,
    this.entrance,
    this.node,
  });

  factory RouteEndpoint.fromPlace(Place p, String nodeId) => RouteEndpoint(
        key: 'place:${p.placeId}',
        name: p.name,
        subtitle: p.floorText,
        nodeId: nodeId,
        locationIds: p.locationIds,
        place: p,
      );

  factory RouteEndpoint.fromEntrance(Entrance e) => RouteEndpoint(
        key: 'entrance:${e.entranceId}',
        name: e.name,
        subtitle: '${e.floorText} · Giriş/Çıkış',
        nodeId: e.nodeId,
        entrance: e,
      );

  factory RouteEndpoint.fromNode(GraphNode n) => RouteEndpoint(
        key: 'node:${n.nodeId}',
        name: n.name?.isNotEmpty == true ? n.name! : 'Konum',
        subtitle: '${floorName(n.floorNo)} · QR konumu',
        nodeId: n.nodeId,
        node: n,
      );

  bool get isEntrance => entrance != null;

  String? get logoOwnerPlaceId => place?.placeId;
}

class AppState extends ChangeNotifier {
  final DatabaseService _dbService = DatabaseService();
  NavigationRepository? _repo;

  Building? building;
  List<Floor> floors = [];
  List<Place> places = [];
  List<Entrance> entrances = [];
  NavGraph? graph;
  double? metersPerUnit;

  /// Harita etiketleri: konumId → ad / tür / birincil kategori.
  final Map<String, String> locationTitles = {};
  final Map<String, PlaceType> locationPlaceTypes = {};
  final Map<String, String> locationCategories = {};

  /// Pakete gömülü marka logoları (placeId → asset).
  LogoIndex logos = LogoIndex.empty;

  bool ready = false;
  String? loadError;

  int currentFloorNo = -2; // Zemin kat ile aç
  RoutePreference preference = RoutePreference.shortest;

  /// Seçili başlangıç/hedef — mağaza, giriş/çıkış veya QR noktası olabilir.
  RouteEndpoint? startEndpoint;
  RouteEndpoint? destinationEndpoint;

  /// Geriye dönük kolaylık: seçim bir mağaza ise Place hâli.
  Place? get selectedStart => startEndpoint?.place;
  Place? get selectedDestination => destinationEndpoint?.place;

  GraphNode? userNode; // QR ile belirlenen konum
  RouteResult? route;
  String? routeError;

  Future<void> initialize() async {
    try {
      final files = <String, String>{};
      for (final f in DatasetBundle.requiredFiles) {
        files[f] = await rootBundle.loadString('assets/data/metropol_istanbul/$f');
      }
      final bundle = DatasetBundle.fromJsonFiles(files);

      final db = await _dbService.database;
      await _dbService.ensureImported(bundle);

      final repo = NavigationRepository(db);
      _repo = repo;
      building = await repo.loadBuilding();
      floors = await repo.loadFloors();
      places = await repo.allPlaces();
      entrances = await repo.loadEntrances();
      graph = await repo.loadGraph();
      metersPerUnit = floors.isEmpty
          ? null
          : floors
              .firstWhere((f) => f.metersPerUnit != null,
                  orElse: () => floors.first)
              .metersPerUnit;
      _buildLocationMeta();
      await _loadLogos();
      ready = true;
    } catch (e) {
      loadError = e.toString();
      if (kDebugMode) {
        debugPrint('AppState.initialize hata: $e');
      }
    }
    notifyListeners();
  }

  Future<void> _loadLogos() async {
    try {
      final raw = await rootBundle.loadString('assets/data/metropol_istanbul/logo_index.json');
      logos = LogoIndex.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (e) {
      // Logo paketi yoksa kategori avatarlarına düşülür.
      if (kDebugMode) debugPrint('Logo index yüklenemedi: $e');
      logos = LogoIndex.empty;
    }
  }

  String? logoFor(Place p) => logos.pathFor(p.placeId);

  void _buildLocationMeta() {
    final placeByLoc = <String, Place>{};
    for (final p in places) {
      for (final id in p.locationIds) {
        placeByLoc.putIfAbsent(id, () => p);
      }
    }
    final g = graph;
    if (g == null) return;
    for (final n in g.nodes.values) {
      final id = n.locationId;
      if (id == null) continue;
      final p = placeByLoc[id];
      locationTitles[id] = (p?.name.isNotEmpty ?? false) ? p!.name : (n.name ?? '');
      locationPlaceTypes[id] = p?.placeType ?? _placeTypeFromNode(n.nodeType);
      locationCategories[id] =
          (p != null && p.categoryNames.isNotEmpty) ? p.categoryNames.first : '';
    }
  }

  static PlaceType _placeTypeFromNode(NodeType t) => switch (t) {
        NodeType.restaurant => PlaceType.restaurant,
        NodeType.cafe => PlaceType.cafe,
        NodeType.entertainment => PlaceType.entertainment,
        NodeType.market => PlaceType.market,
        NodeType.restroom => PlaceType.restroom,
        NodeType.babyCare => PlaceType.babyCare,
        NodeType.prayerRoom => PlaceType.prayerRoom,
        NodeType.information => PlaceType.information,
        NodeType.atm => PlaceType.atm,
        NodeType.valet => PlaceType.valet,
        NodeType.servicePoint => PlaceType.servicePoint,
        _ => PlaceType.store,
      };

  /// SQLite üzerinden yer arama (search ekranı).
  Future<List<Place>> searchPlaces(String query, {String? category, int? floorNo}) async {
    return _repo?.searchPlaces(query, category: category, floorNo: floorNo) ?? const [];
  }

  void setFloor(int floorNo) {
    currentFloorNo = floorNo;
    notifyListeners();
  }

  void setPreference(RoutePreference p) {
    preference = p;
    notifyListeners();
  }

  /// Giriş/çıkışları kat sırasına göre döndürür.
  List<Entrance> get entrancesByFloor {
    final list = [...entrances]..sort((a, b) {
        final f = a.floorNo.compareTo(b.floorNo);
        return f != 0 ? f : a.x.compareTo(b.x);
      });
    return list;
  }

  void selectStart(Place? p) {
    if (p == null) {
      startEndpoint = null;
    } else {
      final nodeId = _nodeIdForPlace(p);
      startEndpoint = nodeId == null ? null : RouteEndpoint.fromPlace(p, nodeId);
    }
    // Mağaza seçimi QR konumunu geçersiz kılar (kullanıcı bilinçli seçti).
    if (p != null) userNode = null;
    route = null;
    notifyListeners();
  }

  void selectDestination(Place? p) {
    if (p == null) {
      destinationEndpoint = null;
    } else {
      final nodeId = _nodeIdForPlace(p);
      destinationEndpoint = nodeId == null ? null : RouteEndpoint.fromPlace(p, nodeId);
    }
    route = null;
    notifyListeners();
  }

  /// Başlangıcı giriş/çıkış noktası yapar.
  void selectStartEntrance(Entrance e) {
    startEndpoint = RouteEndpoint.fromEntrance(e);
    userNode = null;
    route = null;
    currentFloorNo = e.floorNo;
    notifyListeners();
  }

  /// Hedefi giriş/çıkış noktası yapar ("çıkışa git").
  void selectDestinationEntrance(Entrance e) {
    destinationEndpoint = RouteEndpoint.fromEntrance(e);
    route = null;
    notifyListeners();
  }

  /// Herhangi bir uç noktayı (mağaza/giriş/QR) doğrudan atar.
  void setEndpoint({required bool asStart, RouteEndpoint? endpoint}) {
    if (asStart) {
      startEndpoint = endpoint;
      if (endpoint != null) userNode = null;
    } else {
      destinationEndpoint = endpoint;
    }
    route = null;
    notifyListeners();
  }

  /// QR ile kullanıcı konumu belirler.
  Future<bool> setLocationFromQr(String raw) async {
    final repo = _repo;
    if (repo == null) return false;
    final node = await repo.nodeByQrCode(raw);
    if (node == null) return false;
    userNode = node;
    currentFloorNo = node.floorNo;
    final place = await repo.placeOfLocation(node.locationId ?? '');
    startEndpoint = place != null
        ? RouteEndpoint.fromPlace(place, node.nodeId)
        : RouteEndpoint.fromNode(node);
    notifyListeners();
    return true;
  }

  String? _nodeIdForPlace(Place p) {
    final g = graph;
    if (g == null) return null;
    for (final locId in p.locationIds) {
      final node = g.locationNodeByLocationId[locId];
      if (node != null) return node.nodeId;
    }
    return null;
  }

  /// Seçili başlangıç/hedef ve tercihe göre rota hesaplar.
  /// `algorithm` 'dijkstra' (varsayılan) veya 'astar'.
  RouteResult? calculateRoute({String algorithm = 'dijkstra'}) {
    final g = graph;
    if (g == null) return null;
    final dest = destinationEndpoint;
    if (dest == null) {
      routeError = 'Önce bir hedef seçin.';
      notifyListeners();
      return null;
    }

    // Başlangıç: seçili uç nokta (mağaza / giriş) → QR konumu → yoksa hata.
    final startNodeId = startEndpoint?.nodeId ?? userNode?.nodeId;
    final endNodeId = dest.nodeId;
    if (startNodeId == null) {
      routeError = 'Başlangıç veya hedef haritada bulunamadı.';
      notifyListeners();
      return null;
    }
    if (startNodeId == endNodeId) {
      routeError = 'Başlangıç ve hedef aynı konum.';
      notifyListeners();
      return null;
    }

    final result = algorithm == 'astar'
        ? AStar.findShortestPath(g, startNodeId, endNodeId,
            pref: preference, metersPerUnit: metersPerUnit)
        : Dijkstra.findShortestPath(g, startNodeId, endNodeId, pref: preference);

    if (result == null) {
      routeError = switch (preference) {
        RoutePreference.accessible =>
          'Bu tercihle hedefe ulaşılabilecek bir rota yok (erişilebilir dikey geçiş verisi bulunmuyor olabilir).',
        RoutePreference.stairsFree => 'Merdivensiz rota bulunamadı.',
        _ => 'Hedefe ulaşılabilecek bir rota bulunamadı.',
      };
    } else {
      routeError = null;
      currentFloorNo = result.floorSequence.first;
    }
    route = result;
    notifyListeners();
    return result;
  }

  void clearRoute() {
    route = null;
    routeError = null;
    notifyListeners();
  }

  /// Kategori kısayolları için: en sık kullanılan kategoriler.
  List<String> get topCategories {
    final counts = <String, int>{};
    for (final p in places) {
      for (final c in p.categoryNames) {
        counts[c] = (counts[c] ?? 0) + 1;
      }
    }
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries.take(8).map((e) => e.key).toList();
  }

  Map<String, dynamic> get metadataSummary {
    final g = graph;
    return {
      'floors': floors.length,
      'places': places.length,
      'nodes': g?.nodes.length ?? 0,
      'edges': g?.adjacency.values.map((e) => e.length).fold<int>(0, (a, b) => a + b) ?? 0,
      'metersPerUnit': metersPerUnit,
    };
  }

  /// Test desteği: ham metadata anahtarı.
  String? metadataValue(String key) {
    // Not: metadata yalnızca DB'de tutulur; basitlik için anahtarlar
    // asset'ten değil DB sorgusuyla alınır.
    return null;
  }

  static String encodeList(List<dynamic> l) => jsonEncode(l);
}
