/// Veri seti demeti: JSON dosyalarının çözümlenmiş hâli.
/// Üretimde rootBundle'dan, testlerde File'dan doldurulur.
library;

import 'dart:convert';

import '../models/models.dart';

class DatasetBundle {
  final Building building;
  final List<Floor> floors;
  final List<Place> places;
  final List<PlaceLocation> locations;
  final List<GraphNode> graphNodes;
  final List<GraphEdge> graphEdges;
  final List<Entrance> entrances;
  final Map<String, String> metadata;

  const DatasetBundle({
    required this.building,
    required this.floors,
    required this.places,
    required this.locations,
    required this.graphNodes,
    required this.graphEdges,
    required this.entrances,
    required this.metadata,
  });

  /// Ham JSON dosya adları → içerik eşlemesinden demet üretir.
  factory DatasetBundle.fromJsonFiles(Map<String, String> files) {
    dynamic parse(String name) {
      final content = files[name];
      if (content == null) {
        throw StateError('Veri seti dosyası eksik: $name');
      }
      return jsonDecode(content);
    }

    final building = Building.fromJson(parse('building.json') as Map<String, dynamic>);
    final floors = (parse('floors.json') as List)
        .map((e) => Floor.fromJson(e as Map<String, dynamic>))
        .toList();
    final places = (parse('places.json') as List)
        .map((e) => Place.fromJson(e as Map<String, dynamic>))
        .toList();
    final locations = (parse('locations.json') as List)
        .map((e) => PlaceLocation.fromJson(e as Map<String, dynamic>))
        .toList();
    final graphNodes = (parse('graph_nodes.json') as List)
        .map((e) => GraphNode.fromJson(e as Map<String, dynamic>))
        .toList();
    final graphEdges = (parse('graph_edges.json') as List)
        .map((e) => GraphEdge.fromJson(e as Map<String, dynamic>))
        .toList();
    final entranceDoc = parse('entrances.json') as Map<String, dynamic>;
    final entrances = ((entranceDoc['entrances'] as List?) ?? const [])
        .map((e) => Entrance.fromJson(e as Map<String, dynamic>))
        .toList();
    final meta = (parse('dataset_metadata.json') as Map<String, dynamic>)
        .map((k, v) => MapEntry(k.toString(), jsonEncode(v)));

    return DatasetBundle(
      building: building,
      floors: floors,
      places: places,
      locations: locations,
      graphNodes: graphNodes,
      graphEdges: graphEdges,
      entrances: entrances,
      metadata: meta,
    );
  }

  /// Beklenen dosya adları.
  static const requiredFiles = [
    'building.json',
    'floors.json',
    'places.json',
    'locations.json',
    'graph_nodes.json',
    'graph_edges.json',
    'entrances.json',
    'dataset_metadata.json',
  ];
}
