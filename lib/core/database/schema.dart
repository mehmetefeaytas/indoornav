/// SQLite şeması (brief §7): buildings, floors, nodes, edges, places,
/// map_assets, dataset_metadata, qr_locations, entrances.
library;

/// v2: `entrances` tablosu (giriş/çıkış noktaları) eklendi.
const int databaseVersion = 2;

const List<String> schemaStatements = [
  '''
  CREATE TABLE buildings (
    building_id TEXT PRIMARY KEY,
    external_id TEXT,
    name TEXT NOT NULL,
    address TEXT,
    phone TEXT,
    email TEXT,
    latitude REAL,
    longitude REAL,
    opening_hours TEXT
  )
  ''',
  '''
  CREATE TABLE floors (
    floor_id TEXT PRIMARY KEY,
    building_id TEXT NOT NULL REFERENCES buildings(building_id),
    level_no INTEGER NOT NULL,
    name TEXT NOT NULL,
    map_asset TEXT NOT NULL,
    width REAL NOT NULL,
    height REAL NOT NULL,
    meters_per_unit REAL
  )
  ''',
  '''
  CREATE TABLE nodes (
    node_id TEXT PRIMARY KEY,
    building_id TEXT NOT NULL,
    floor_id TEXT REFERENCES floors(floor_id),
    floor_no INTEGER NOT NULL,
    node_type TEXT NOT NULL,
    name TEXT,
    x REAL NOT NULL,
    y REAL NOT NULL,
    normalized_x REAL NOT NULL,
    normalized_y REAL NOT NULL,
    location_id TEXT,
    door_node_id TEXT,
    verification_status TEXT
  )
  ''',
  '''
  CREATE INDEX idx_nodes_floor ON nodes(floor_no)
  ''',
  '''
  CREATE INDEX idx_nodes_location ON nodes(location_id)
  ''',
  '''
  CREATE TABLE edges (
    edge_id TEXT PRIMARY KEY,
    source_node_id TEXT NOT NULL REFERENCES nodes(node_id),
    destination_node_id TEXT NOT NULL REFERENCES nodes(node_id),
    distance_meters REAL NOT NULL,
    edge_type TEXT NOT NULL,
    is_bidirectional INTEGER NOT NULL DEFAULT 1,
    is_accessible INTEGER NOT NULL DEFAULT 1,
    estimated_travel_time_sec REAL NOT NULL DEFAULT 0,
    is_active INTEGER NOT NULL DEFAULT 1,
    verification_status TEXT
  )
  ''',
  '''
  CREATE INDEX idx_edges_source ON edges(source_node_id)
  ''',
  '''
  CREATE INDEX idx_edges_destination ON edges(destination_node_id)
  ''',
  '''
  CREATE TABLE places (
    place_id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    place_type TEXT NOT NULL,
    category_names TEXT,
    floor_nos TEXT,
    location_ids TEXT,
    logo_url TEXT,
    slug TEXT,
    phone TEXT,
    is_soon INTEGER NOT NULL DEFAULT 0
  )
  ''',
  '''
  CREATE TABLE map_assets (
    asset_id TEXT PRIMARY KEY,
    floor_id TEXT NOT NULL REFERENCES floors(floor_id),
    path TEXT NOT NULL,
    width REAL NOT NULL,
    height REAL NOT NULL
  )
  ''',
  '''
  CREATE TABLE dataset_metadata (
    key TEXT PRIMARY KEY,
    value TEXT
  )
  ''',
  '''
  CREATE TABLE qr_locations (
    node_id TEXT PRIMARY KEY REFERENCES nodes(node_id),
    code TEXT NOT NULL,
    floor_id TEXT
  )
  ''',
  entrancesTable,
];

/// Giriş/çıkış noktaları (v2). `node_id` rota motorunun bağlandığı düğüm.
const String entrancesTable = '''
  CREATE TABLE entrances (
    entrance_id TEXT PRIMARY KEY,
    building_id TEXT NOT NULL,
    floor_no INTEGER NOT NULL,
    floor_label TEXT,
    name TEXT NOT NULL,
    short_name TEXT,
    x REAL NOT NULL,
    y REAL NOT NULL,
    node_id TEXT NOT NULL REFERENCES nodes(node_id),
    verification_status TEXT
  )
  ''';

const String entrancesIndex = '''
  CREATE INDEX idx_entrances_floor ON entrances(floor_no)
  ''';
