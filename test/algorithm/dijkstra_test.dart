/// Dijkstra birim testleri (brief §13.1–13.6):
/// 1) en kısa yol, 2) alternatif rota, 3) çok katlı, 4) ulaşılamayan düğüm,
/// 5) pasif kenar, 6) erişilebilir rota + aynı başlangıç/hedef.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:indoornav/core/constants/app_constants.dart';
import 'package:indoornav/core/models/models.dart';
import 'package:indoornav/features/navigation/algorithm/dijkstra.dart';
import 'package:indoornav/features/navigation/models/route_models.dart';

import '../helpers/test_dataset.dart';

NavGraph _smallGraph() {
  final nodes = [
    _n('A', 0, 0, 0),
    _n('B', 10, 0, 0),
    _n('C', 20, 0, 0),
    _n('D', 10, 10, 0),
    _n('E', 10, 5, 1), // üst kat
    _n('Z', 100, 100, 0), // izole düğüm
  ];
  final edges = [
    _e('A', 'B', 10),
    _e('B', 'C', 10),
    _e('A', 'D', 12),
    _e('D', 'C', 12), // A→D→C = 24, A→B→C = 20 → kısa olan B yolu
    _e('B', 'E', 5, type: EdgeType.escalator),
    _e('D', 'E', 5, type: EdgeType.stairs),
    _e('A', 'Z', 999, type: EdgeType.corridor, active: false), // pasif kenar
  ];
  return NavGraph.build(nodes: nodes, edges: edges, locations: const []);
}

GraphNode _n(String id, double x, double y, int floorNo) => GraphNode(
      nodeId: id, floorNo: floorNo, x: x, y: y, nodeType: NodeType.corridor);

GraphEdge _e(String a, String b, double len,
    {EdgeType type = EdgeType.corridor, bool active = true, bool accessible = true}) {
  return GraphEdge(
    edgeId: 'e$a-$b-${len.toInt()}',
    sourceNodeId: a,
    destinationNodeId: b,
    distanceMeters: len,
    edgeType: type,
    isAccessible: accessible,
    estimatedTravelTimeSec: len / 1.3,
    isActive: active,
  );
}

void main() {
  group('Dijkstra — temel senaryolar', () {
    test('aynı katta en kısa yol doğru mesafe ve düğüm sırası verir', () {
      final g = _smallGraph();
      final r = Dijkstra.findShortestPath(g, 'A', 'C')!;
      expect(r.nodeIds, equals(['A', 'B', 'C']));
      expect(r.totalDistanceM, closeTo(20, 0.001));
      expect(r.floorSequence, equals([0]));
      expect(r.instructions.first.type, equals(InstructionType.start));
      expect(r.instructions.last.type, equals(InstructionType.arrive));
    });

    test('uzun kenar pasifse (isActive=false) kullanılmaz', () {
      final g = _smallGraph();
      // A→Z kenarı pasif: Z'ye ulaşım yok
      final r = Dijkstra.findShortestPath(g, 'A', 'Z');
      expect(r, isNull);
    });

    test('ulaşılamayan hedef → null', () {
      final g = _smallGraph();
      final r = Dijkstra.findShortestPath(g, 'Z', 'A');
      expect(r, isNull);
    });

    test('başlangıç == hedef → tek düğümlük rota', () {
      final g = _smallGraph();
      final r = Dijkstra.findShortestPath(g, 'A', 'A')!;
      expect(r.nodeIds, equals(['A']));
      expect(r.totalDistanceM, 0);
    });

    test('çok katlı rota: kat dizisi ve dikey kenar', () {
      final g = _smallGraph();
      final r = Dijkstra.findShortestPath(g, 'A', 'E')!;
      // A→B→E = 10 + 5 = 15 (escalator) vs A→D→E = 12+5 = 17 (stairs)
      expect(r.nodeIds, equals(['A', 'B', 'E']));
      expect(r.totalDistanceM, closeTo(15, 0.001));
      expect(r.floorSequence, equals([0, 1]));
      expect(r.floorChangeCount, 1);
      expect(r.edges.any((e) => e.edgeType == EdgeType.escalator), isTrue);
    });

    test('merdivensiz tercih: STAIRS kenarları elenir', () {
      final g = _smallGraph();
      // A→D→E (stairs) yasak → kalan tek yol A→B→E (escalator) = 15
      final r = Dijkstra.findShortestPath(g, 'A', 'E', pref: RoutePreference.stairsFree)!;
      expect(r.nodeIds, equals(['A', 'B', 'E']));
      expect(r.edges.every((e) => e.edgeType != EdgeType.stairs), isTrue);
    });

    test('erişilebilir tercih: escalator + stairs elenir → üst kata rota yok', () {
      final g = _smallGraph();
      final r = Dijkstra.findShortestPath(g, 'A', 'E', pref: RoutePreference.accessible);
      expect(r, isNull, reason: 'yalnızca asansör dikey geçişi erişilebilirdir');
    });

    test('asansör tercihli: dikey geçişte asansör önceliklendirilir (ceza uygulanır)', () {
      final g = _smallGraph();
      // escalator 5m × 3 ceza = 15 etkin; stairs 5 × 3 = 15 etkin
      // A→B→E = 10 + 15 = 25 etkin; A→D→E = 12 + 15 = 27 etkin → hâlâ B yolu
      final r = Dijkstra.findShortestPath(g, 'A', 'E', pref: RoutePreference.elevatorPreferred)!;
      expect(r.nodeIds, equals(['A', 'B', 'E']));
    });

    test('alternatif rota: kapatılan ana yol üzerine ikinci rota bulunur', () {
      // A→B kenarını pasifleştir: A→D→C kullanılmalı
      final nodes = [_n('A', 0, 0, 0), _n('B', 10, 0, 0), _n('C', 20, 0, 0), _n('D', 10, 10, 0)];
      final edges = [
        _e('A', 'B', 10, active: false), // kapalı
        _e('B', 'C', 10),
        _e('A', 'D', 12),
        _e('D', 'C', 12),
      ];
      final g = NavGraph.build(nodes: nodes, edges: edges, locations: const []);
      final r = Dijkstra.findShortestPath(g, 'A', 'C')!;
      expect(r.nodeIds, equals(['A', 'D', 'C']));
      expect(r.totalDistanceM, closeTo(24, 0.001));
    });

    test('talimatlar gerçek graf bağlantılarından türetilir', () {
      final g = _smallGraph();
      final r = Dijkstra.findShortestPath(g, 'A', 'E')!;
      expect(r.instructions, isNotEmpty);
      expect(r.instructions.last.text, contains('Hedef'));
      expect(r.instructions.last.text, contains('Kat 1'));
      // dikey geçiş talimatı kat adı içerir
      final vertical = r.instructions.where((i) =>
          i.type == InstructionType.escalator || i.type == InstructionType.elevator);
      expect(vertical, isNotEmpty);
      expect(vertical.first.text, contains('Kat'));
    });
  });

  group('Dijkstra — öncelik kuyruğu davranışı', () {
    test('grid graf üzerinde bilinen mesafe', () {
      final g = buildGridGraph(cols: 10, rows: 10, floorNo: 0, prefix: 'q');
      final r = Dijkstra.findShortestPath(g, 'q0', 'q99')!;
      // köşeden köşeye: 9 sağ + 9 aşağı = 18 kenar × 10 m = 180 m
      expect(r.totalDistanceM, closeTo(180, 0.001));
      expect(r.nodeIds.length, 19);
    });
  });
}
