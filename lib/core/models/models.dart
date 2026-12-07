/// Veri seti modelleri — JSON şemaları tools/data_pipeline çıktılarıyla birebir.
library;

import '../constants/app_constants.dart';

class Building {
  final String buildingId;
  final String name;
  final String address;
  final String phone;
  final String email;
  final double? latitude;
  final double? longitude;
  final String openingHours;

  const Building({
    required this.buildingId,
    required this.name,
    required this.address,
    required this.phone,
    required this.email,
    this.latitude,
    this.longitude,
    required this.openingHours,
  });

  factory Building.fromJson(Map<String, dynamic> j) => Building(
        buildingId: j['buildingId'] as String,
        name: j['name'] as String,
        address: j['address'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        email: j['email'] as String? ?? '',
        latitude: (j['latitude'] as num?)?.toDouble(),
        longitude: (j['longitude'] as num?)?.toDouble(),
        openingHours: j['openingHours'] as String? ?? '',
      );
}

class Floor {
  final String floorId;
  final String buildingId;
  final int levelNo;
  final String name;
  final String mapAsset;
  final double width;
  final double height;
  final double? metersPerUnit;

  const Floor({
    required this.floorId,
    required this.buildingId,
    required this.levelNo,
    required this.name,
    required this.mapAsset,
    required this.width,
    required this.height,
    this.metersPerUnit,
  });

  factory Floor.fromJson(Map<String, dynamic> j) => Floor(
        floorId: j['floorId'] as String,
        buildingId: j['buildingId'] as String,
        levelNo: (j['levelNo'] as num).toInt(),
        name: j['name'] as String,
        mapAsset: j['mapAsset'] as String,
        width: (j['width'] as num?)?.toDouble() ?? NavConstants.svgWidth,
        height: (j['height'] as num?)?.toDouble() ?? NavConstants.svgHeight,
        metersPerUnit: (j['metersPerUnit'] as num?)?.toDouble(),
      );

  String get displayName => floorName(levelNo);
}

class Place {
  final String placeId;
  final String name;
  final PlaceType placeType;
  final List<String> categoryNames;
  final List<int> floorNos;
  final List<String> locationIds;
  final String? logoUrl;
  final String? phone;

  const Place({
    required this.placeId,
    required this.name,
    required this.placeType,
    required this.categoryNames,
    required this.floorNos,
    required this.locationIds,
    this.logoUrl,
    this.phone,
  });

  factory Place.fromJson(Map<String, dynamic> j) => Place(
        placeId: j['placeId'] as String,
        name: j['name'] as String,
        placeType: PlaceType.parse(j['placeType'] as String? ?? 'STORE'),
        categoryNames: (j['categoryNames'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        floorNos: (j['floorNos'] as List?)?.map((e) => (e as num).toInt()).toList() ?? const [],
        locationIds: (j['locationIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        logoUrl: j['logoUrl'] as String?,
        phone: j['phone'] as String?,
      );

  String get floorText => floorNos.map(floorName).join(', ');
}

/// SVG kat planı üzerindeki fiziksel konum (mağaza kapısı / hizmet noktası).
class PlaceLocation {
  final String locationId;
  final String floorId;
  final int floorNo;
  final String title;
  final List<String> placeIds;
  final double? x;
  final double? y;
  final double? nx;
  final double? ny;
  final String? doorNodeId;

  const PlaceLocation({
    required this.locationId,
    required this.floorId,
    required this.floorNo,
    required this.title,
    required this.placeIds,
    this.x,
    this.y,
    this.nx,
    this.ny,
    this.doorNodeId,
  });

  factory PlaceLocation.fromJson(Map<String, dynamic> j) {
    final center = j['center'] as Map<String, dynamic>?;
    final normalized = j['normalized'] as Map<String, dynamic>?;
    final dx = (center?['x'] as num?)?.toDouble();
    final dy = (center?['y'] as num?)?.toDouble();
    final dnx = (normalized?['x'] as num?)?.toDouble();
    final dny = (normalized?['y'] as num?)?.toDouble();
    return PlaceLocation(
      locationId: j['locationId'] as String,
      floorId: j['floorId'] as String,
      floorNo: (j['floorNo'] as num).toInt(),
      title: j['title'] as String? ?? '',
      placeIds: (j['placeIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      x: dx,
      y: dy,
      nx: dnx,
      ny: dny,
      doorNodeId: null,
    );
  }

  String get floorLabel => floorName(floorNo);
}

/// Bina giriş/çıkış noktası (resmî kat planındaki giriş oklarından türetildi).
class Entrance {
  final String entranceId;
  final String buildingId;
  final int floorNo;
  final String floorLabel;
  final String name;
  final String shortName;
  final double x;
  final double y;
  final String nodeId;
  final String verificationStatus;

  const Entrance({
    required this.entranceId,
    required this.buildingId,
    required this.floorNo,
    required this.floorLabel,
    required this.name,
    required this.shortName,
    required this.x,
    required this.y,
    required this.nodeId,
    this.verificationStatus = 'derived',
  });

  factory Entrance.fromJson(Map<String, dynamic> j) => Entrance(
        entranceId: j['entranceId'] as String,
        buildingId: j['buildingId'] as String? ?? 'metropol_istanbul',
        floorNo: (j['floorNo'] as num).toInt(),
        floorLabel: j['floorLabel'] as String? ?? '',
        name: j['name'] as String,
        shortName: j['shortName'] as String? ?? j['name'] as String,
        x: (j['x'] as num).toDouble(),
        y: (j['y'] as num).toDouble(),
        nodeId: j['nodeId'] as String,
        verificationStatus: j['verificationStatus'] as String? ?? 'derived',
      );

  String get floorText => floorLabel.isNotEmpty ? floorLabel : floorName(floorNo);
}

/// Graf düğümü.
class GraphNode {
  final String nodeId;
  final int floorNo;
  final double x;
  final double y;
  final NodeType nodeType;
  final String? locationId;
  final String? name;
  final List<String> placeIds;
  final String? doorNodeId;
  final String verificationStatus;

  const GraphNode({
    required this.nodeId,
    required this.floorNo,
    required this.x,
    required this.y,
    required this.nodeType,
    this.locationId,
    this.name,
    this.placeIds = const [],
    this.doorNodeId,
    this.verificationStatus = 'verified',
  });

  factory GraphNode.fromJson(Map<String, dynamic> j) => GraphNode(
        nodeId: j['nodeId'] as String,
        floorNo: (j['floorNo'] as num).toInt(),
        x: (j['x'] as num).toDouble(),
        y: (j['y'] as num).toDouble(),
        nodeType: NodeType.parse(j['nodeType'] as String? ?? 'CORRIDOR'),
        locationId: j['locationId'] as String?,
        name: j['name'] as String?,
        placeIds: (j['placeIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        doorNodeId: j['doorNodeId'] as String?,
        verificationStatus: j['verificationStatus'] as String? ?? 'verified',
      );

  bool get isLocationNode => locationId != null;
}

/// Graf kenarı.
class GraphEdge {
  final String edgeId;
  final String sourceNodeId;
  final String destinationNodeId;
  final double distanceMeters;
  final EdgeType edgeType;
  final bool isBidirectional;
  final bool isAccessible;
  final double estimatedTravelTimeSec;
  final bool isActive;
  final String verificationStatus;

  const GraphEdge({
    required this.edgeId,
    required this.sourceNodeId,
    required this.destinationNodeId,
    required this.distanceMeters,
    required this.edgeType,
    this.isBidirectional = true,
    this.isAccessible = true,
    this.estimatedTravelTimeSec = 0,
    this.isActive = true,
    this.verificationStatus = 'verified',
  });

  factory GraphEdge.fromJson(Map<String, dynamic> j) => GraphEdge(
        edgeId: j['edgeId'] as String,
        sourceNodeId: j['sourceNodeId'] as String,
        destinationNodeId: j['destinationNodeId'] as String,
        distanceMeters: (j['distanceMeters'] as num).toDouble(),
        edgeType: EdgeType.parse(j['edgeType'] as String? ?? 'CORRIDOR'),
        isBidirectional: j['isBidirectional'] as bool? ?? true,
        isAccessible: j['isAccessible'] as bool? ?? true,
        estimatedTravelTimeSec: (j['estimatedTravelTimeSec'] as num?)?.toDouble() ?? 0,
        isActive: j['isActive'] as bool? ?? true,
        verificationStatus: j['verificationStatus'] as String? ?? 'verified',
      );
}

/// Belleğe yüklenen komşuluk listeli graf.
class NavGraph {
  final Map<String, GraphNode> nodes;
  final Map<String, List<GraphEdge>> adjacency;
  final Map<String, PlaceLocation> locationsById;
  final Map<String, GraphNode> locationNodeByLocationId;

  NavGraph({
    required this.nodes,
    required this.adjacency,
    required this.locationsById,
    required this.locationNodeByLocationId,
  });

  static NavGraph empty() => NavGraph(
        nodes: const {},
        adjacency: const {},
        locationsById: const {},
        locationNodeByLocationId: const {},
      );

  static NavGraph build({
    required List<GraphNode> nodes,
    required List<GraphEdge> edges,
    required List<PlaceLocation> locations,
  }) {
    final nodeMap = {for (final n in nodes) n.nodeId: n};
    final adj = <String, List<GraphEdge>>{};
    for (final e in edges) {
      if (!e.isActive) continue;
      adj.putIfAbsent(e.sourceNodeId, () => []).add(e);
      if (e.isBidirectional) adj.putIfAbsent(e.destinationNodeId, () => []).add(e);
    }
    final locMap = {for (final l in locations) l.locationId: l};
    final locNodeMap = <String, GraphNode>{};
    for (final n in nodes) {
      final locId = n.locationId;
      if (locId != null) locNodeMap[locId] = n;
    }
    // konumların kapı kenarları: konum düğümü ↔ kapı düğümü DOORWAY olarak
    // graph_edges içinde zaten var; ek işlem gerekmez.
    return NavGraph(
      nodes: nodeMap,
      adjacency: adj,
      locationsById: locMap,
      locationNodeByLocationId: locNodeMap,
    );
  }

  List<GraphEdge> edgesOf(String nodeId) => adjacency[nodeId] ?? const [];

  /// Tercih filtresine göre kenar ağırlığı; kullanılamaz kenarlar için null.
  double? edgeWeight(GraphEdge e, RoutePreference pref) {
    switch (pref) {
      case RoutePreference.shortest:
        break;
      case RoutePreference.stairsFree:
        if (e.edgeType == EdgeType.stairs) return null;
      case RoutePreference.accessible:
        if (e.edgeType == EdgeType.stairs || e.edgeType == EdgeType.escalator) return null;
        if (!e.isAccessible) return null;
      case RoutePreference.elevatorPreferred:
        if (e.edgeType == EdgeType.escalator || e.edgeType == EdgeType.stairs) {
          return e.distanceMeters * 3.0; // caydırıcı ama geçilebilir
        }
    }
    return e.distanceMeters;
  }

  Iterable<GraphNode> nodesOnFloor(int floorNo) =>
      nodes.values.where((n) => n.floorNo == floorNo);
}
