/// SQLite üzerinden graf yükleme ve arama sorguları.
library;

import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../constants/app_constants.dart';
import '../models/models.dart';

class NavigationRepository {
  final Database db;
  NavigationRepository(this.db);

  Future<Building> loadBuilding() async {
    final rows = await db.query('buildings', limit: 1);
    if (rows.isEmpty) throw StateError('buildings tablosu boş');
    final r = rows.first;
    return Building(
      buildingId: r['building_id'] as String,
      name: r['name'] as String,
      address: r['address'] as String? ?? '',
      phone: r['phone'] as String? ?? '',
      email: r['email'] as String? ?? '',
      latitude: r['latitude'] as double?,
      longitude: r['longitude'] as double?,
      openingHours: r['opening_hours'] as String? ?? '',
    );
  }

  Future<List<Floor>> loadFloors() async {
    final rows = await db.query('floors', orderBy: 'level_no ASC');
    return rows
        .map((r) => Floor(
              floorId: r['floor_id'] as String,
              buildingId: r['building_id'] as String,
              levelNo: r['level_no'] as int,
              name: r['name'] as String,
              mapAsset: r['map_asset'] as String,
              width: r['width'] as double,
              height: r['height'] as double,
              metersPerUnit: r['meters_per_unit'] as double?,
            ))
        .toList();
  }

  /// Grafı belleğe komşuluk listesi olarak yükler (brief §5).
  Future<NavGraph> loadGraph() async {
    final nodeRows = await db.query('nodes');
    final edgeRows = await db.query('edges', where: 'is_active = 1');
    final locRows = await db.rawQuery('''
      SELECT n.node_id, n.location_id, n.door_node_id, n.floor_no, n.name, n.node_type,
             n.x, n.y, n.normalized_x, n.normalized_y, n.verification_status
      FROM nodes n WHERE n.location_id IS NOT NULL
    ''');

    final nodes = nodeRows
        .map((r) => GraphNode(
              nodeId: r['node_id'] as String,
              floorNo: r['floor_no'] as int,
              x: r['x'] as double,
              y: r['y'] as double,
              nodeType: NodeType.parse(r['node_type'] as String),
              locationId: r['location_id'] as String?,
              name: r['name'] as String?,
              doorNodeId: r['door_node_id'] as String?,
              verificationStatus: r['verification_status'] as String? ?? 'verified',
            ))
        .toList();

    final edges = edgeRows
        .map((r) => GraphEdge(
              edgeId: r['edge_id'] as String,
              sourceNodeId: r['source_node_id'] as String,
              destinationNodeId: r['destination_node_id'] as String,
              distanceMeters: r['distance_meters'] as double,
              edgeType: EdgeType.parse(r['edge_type'] as String),
              isBidirectional: (r['is_bidirectional'] as int) == 1,
              isAccessible: (r['is_accessible'] as int) == 1,
              estimatedTravelTimeSec: (r['estimated_travel_time_sec'] as num?)?.toDouble() ?? 0,
              isActive: (r['is_active'] as int) == 1,
              verificationStatus: r['verification_status'] as String? ?? 'verified',
            ))
        .toList();

    final floorIds = await _floorIds();
    final locations = locRows
        .map((r) => PlaceLocation(
              locationId: r['location_id'] as String,
              floorId: floorIds[r['floor_no'] as int] ?? '',
              floorNo: r['floor_no'] as int,
              title: r['name'] as String? ?? '',
              placeIds: const [],
              x: r['x'] as double,
              y: r['y'] as double,
              nx: r['normalized_x'] as double?,
              ny: r['normalized_y'] as double?,
              doorNodeId: r['door_node_id'] as String?,
            ))
        .toList();

    return NavGraph.build(nodes: nodes, edges: edges, locations: locations);
  }

  Future<Map<int, String>> _floorIds() async {
    final rows = await db.query('floors');
    return {for (final r in rows) r['level_no'] as int: r['floor_id'] as String};
  }

  /// Yer arama: ada göre (SQLite LIKE) + kategori filtresi.
  Future<List<Place>> searchPlaces(String query, {String? category, int? floorNo}) async {
    final where = <String>['1=1'];
    final args = <Object>[];
    if (query.trim().isNotEmpty) {
      where.add('name LIKE ?');
      args.add('%${query.trim()}%');
    }
    if (category != null && category.isNotEmpty) {
      where.add('category_names LIKE ?');
      args.add('%"$category"%');
    }
    if (floorNo != null) {
      where.add('floor_nos LIKE ?');
      args.add('%$floorNo%');
    }
    final rows = await db.query('places',
        where: where.join(' AND '), whereArgs: args, orderBy: 'name COLLATE NOCASE');
    return rows.map(_placeFromRow).toList();
  }

  /// Tüm yerler (kategoriler ve benzeri için).
  Future<List<Place>> allPlaces() async {
    final rows = await db.query('places', orderBy: 'name COLLATE NOCASE');
    return rows.map(_placeFromRow).toList();
  }

  /// Giriş/çıkış noktaları (kat sırasına göre).
  Future<List<Entrance>> loadEntrances() async {
    final rows = await db.query('entrances', orderBy: 'floor_no ASC, x ASC');
    return rows
        .map((r) => Entrance(
              entranceId: r['entrance_id'] as String,
              buildingId: r['building_id'] as String? ?? 'metropol_istanbul',
              floorNo: r['floor_no'] as int,
              floorLabel: r['floor_label'] as String? ?? '',
              name: r['name'] as String,
              shortName: r['short_name'] as String? ?? r['name'] as String,
              x: r['x'] as double,
              y: r['y'] as double,
              nodeId: r['node_id'] as String,
              verificationStatus: r['verification_status'] as String? ?? 'derived',
            ))
        .toList();
  }

  Place _placeFromRow(Map<String, Object?> r) {
    List<String> parseList(dynamic v) =>
        v == null ? const [] : (jsonDecode(v as String) as List).map((e) => e.toString()).toList();
    List<int> parseInts(dynamic v) => v == null
        ? const []
        : (jsonDecode(v as String) as List).map((e) => (e as num).toInt()).toList();
    return Place(
      placeId: r['place_id'] as String,
      name: r['name'] as String,
      placeType: PlaceType.parse(r['place_type'] as String),
      categoryNames: parseList(r['category_names']),
      floorNos: parseInts(r['floor_nos']),
      locationIds: parseList(r['location_ids']),
      logoUrl: r['logo_url'] as String?,
      phone: r['phone'] as String?,
    );
  }

  /// QR kodundan konum düğümü bulur.
  Future<GraphNode?> nodeByQrCode(String raw) async {
    final decoded = QrFormat.decode(raw);
    final locationId = decoded.locationId;
    if (locationId == null) return null;
    final rows = await db.query('nodes',
        where: 'location_id = ?', whereArgs: [locationId], limit: 1);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return GraphNode(
      nodeId: r['node_id'] as String,
      floorNo: r['floor_no'] as int,
      x: r['x'] as double,
      y: r['y'] as double,
      nodeType: NodeType.parse(r['node_type'] as String),
      locationId: r['location_id'] as String?,
      name: r['name'] as String?,
      doorNodeId: r['door_node_id'] as String?,
    );
  }

  /// Konum ID'sinden yer bulur.
  Future<Place?> placeOfLocation(String locationId) async {
    final rows = await db.query('places', limit: 200);
    for (final r in rows) {
      final locs = (r['location_ids'] as String?) ?? '[]';
      if ((jsonDecode(locs) as List).contains(locationId)) {
        return _placeFromRow(r);
      }
    }
    return null;
  }
}
