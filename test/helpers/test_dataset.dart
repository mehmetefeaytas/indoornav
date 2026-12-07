/// Test yardımcıları: gerçek veri setini dosyadan yükler.
library;

import 'dart:io';

import 'package:indoornav/core/constants/app_constants.dart';
import 'package:indoornav/core/database/dataset_bundle.dart';
import 'package:indoornav/core/models/models.dart';
import 'package:sqflite/sqflite.dart';

const dataDir = 'assets/data/metropol_istanbul';

/// Test veritabanı şeması (lib/core/database/schema.dart ile eşdeğer DDL).
Future<void> createTestSchema(Database db) async {
  await db.execute('''CREATE TABLE buildings (
    building_id TEXT PRIMARY KEY, external_id TEXT, name TEXT NOT NULL, address TEXT,
    phone TEXT, email TEXT, latitude REAL, longitude REAL, opening_hours TEXT)''');
  await db.execute('''CREATE TABLE floors (
    floor_id TEXT PRIMARY KEY, building_id TEXT NOT NULL, level_no INTEGER NOT NULL,
    name TEXT NOT NULL, map_asset TEXT NOT NULL, width REAL NOT NULL, height REAL NOT NULL,
    meters_per_unit REAL)''');
  await db.execute('''CREATE TABLE nodes (
    node_id TEXT PRIMARY KEY, building_id TEXT NOT NULL, floor_id TEXT, floor_no INTEGER NOT NULL,
    node_type TEXT NOT NULL, name TEXT, x REAL NOT NULL, y REAL NOT NULL,
    normalized_x REAL NOT NULL, normalized_y REAL NOT NULL, location_id TEXT,
    door_node_id TEXT, verification_status TEXT)''');
  await db.execute('CREATE INDEX idx_nodes_floor ON nodes(floor_no)');
  await db.execute('CREATE INDEX idx_nodes_location ON nodes(location_id)');
  await db.execute('''CREATE TABLE edges (
    edge_id TEXT PRIMARY KEY, source_node_id TEXT NOT NULL, destination_node_id TEXT NOT NULL,
    distance_meters REAL NOT NULL, edge_type TEXT NOT NULL, is_bidirectional INTEGER NOT NULL,
    is_accessible INTEGER NOT NULL, estimated_travel_time_sec REAL NOT NULL,
    is_active INTEGER NOT NULL, verification_status TEXT)''');
  await db.execute('CREATE INDEX idx_edges_source ON edges(source_node_id)');
  await db.execute('CREATE INDEX idx_edges_destination ON edges(destination_node_id)');
  await db.execute('''CREATE TABLE places (
    place_id TEXT PRIMARY KEY, name TEXT NOT NULL, place_type TEXT NOT NULL,
    category_names TEXT, floor_nos TEXT, location_ids TEXT, logo_url TEXT, slug TEXT,
    phone TEXT, is_soon INTEGER NOT NULL DEFAULT 0)''');
  await db.execute('''CREATE TABLE map_assets (
    asset_id TEXT PRIMARY KEY, floor_id TEXT NOT NULL, path TEXT NOT NULL,
    width REAL NOT NULL, height REAL NOT NULL)''');
  await db.execute('CREATE TABLE dataset_metadata (key TEXT PRIMARY KEY, value TEXT)');
  await db.execute('CREATE TABLE qr_locations (node_id TEXT PRIMARY KEY, code TEXT NOT NULL, floor_id TEXT)');
  await db.execute('''CREATE TABLE entrances (
    entrance_id TEXT PRIMARY KEY, building_id TEXT NOT NULL, floor_no INTEGER NOT NULL,
    floor_label TEXT, name TEXT NOT NULL, short_name TEXT, x REAL NOT NULL, y REAL NOT NULL,
    node_id TEXT NOT NULL, verification_status TEXT)''');
  await db.execute('CREATE INDEX idx_entrances_floor ON entrances(floor_no)');
}

DatasetBundle loadRealBundle() {
  final files = <String, String>{};
  for (final f in DatasetBundle.requiredFiles) {
    final path = '$dataDir/$f';
    if (!File(path).existsSync()) {
      throw StateError('Test verisi eksik: $path (önce pipeline çalıştırın)');
    }
    files[f] = File(path).readAsStringSync();
  }
  return DatasetBundle.fromJsonFiles(files);
}

NavGraph loadRealGraph() {
  final b = loadRealBundle();
  return NavGraph.build(
    nodes: b.graphNodes,
    edges: b.graphEdges,
    locations: b.locations,
  );
}

/// Konum ID'sinden graf düğümü bulur.
GraphNode? nodeOf(NavGraph g, String locationId) =>
    g.locationNodeByLocationId[locationId];

/// Sentetik test grafı üretici: NxM grid + katlar.
NavGraph buildGridGraph({
  required int cols,
  required int rows,
  required int floorNo,
  double edgeLength = 10,
  String prefix = 'g',
}) {
  final nodes = <GraphNode>[];
  final edges = <GraphEdge>[];
  var n = 0;
  for (var y = 0; y < rows; y++) {
    for (var x = 0; x < cols; x++) {
      nodes.add(GraphNode(
        nodeId: '$prefix${n++}',
        floorNo: floorNo,
        x: x * edgeLength.toDouble(),
        y: y * edgeLength.toDouble(),
        nodeType: NodeType.corridor,
      ));
    }
  }
  var e = 0;
  GraphEdge mk(String a, String b, [double? len, EdgeType? type]) => GraphEdge(
        edgeId: '$prefix-e${e++}',
        sourceNodeId: a,
        destinationNodeId: b,
        distanceMeters: len ?? edgeLength,
        edgeType: type ?? EdgeType.corridor,
        estimatedTravelTimeSec: (len ?? edgeLength) / 1.3,
      );

  for (var y = 0; y < rows; y++) {
    for (var x = 0; x < cols; x++) {
      final id = '$prefix${y * cols + x}';
      if (x + 1 < cols) edges.add(mk(id, '$prefix${y * cols + x + 1}'));
      if (y + 1 < rows) edges.add(mk(id, '$prefix${(y + 1) * cols + x}'));
    }
  }
  return NavGraph.build(nodes: nodes, edges: edges, locations: const []);
}
