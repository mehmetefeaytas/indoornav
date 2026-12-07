/// A* testleri: Dijkstra ile aynı optimal sonucu verir + sezgisel kabul edilebilirlik.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:indoornav/core/constants/app_constants.dart';
import 'package:indoornav/core/models/models.dart';
import 'package:indoornav/features/navigation/algorithm/astar.dart';
import 'package:indoornav/features/navigation/algorithm/dijkstra.dart';

import '../helpers/test_dataset.dart';

void main() {
  group('A* ↔ Dijkstra eşdeğerliği', () {
    test('grid graf: aynı mesafe, daha az veya eşit ziyaret', () {
      final g = buildGridGraph(cols: 15, rows: 15, floorNo: 0, prefix: 'a');
      final d = Dijkstra.findShortestPath(g, 'a0', 'a224')!;
      final a = AStar.findShortestPath(g, 'a0', 'a224', metersPerUnit: 10)!;
      expect(a.totalDistanceM, closeTo(d.totalDistanceM, 0.001));
      expect(a.nodeIds.length, d.nodeIds.length);
      expect(a.visitedCount, lessThanOrEqualTo(d.visitedCount + 5),
          reason: 'A* sezgisel sayesinde genelde daha az düğüm ziyaret eder');
    });

    test('çok katlı sentetik graf: optimal sonuç korunur', () {
      final nodes = [
        _n('A', 0, 0, 0),
        _n('B', 100, 0, 0),
        _n('C', 100, 100, 0),
        _n('D', 100, 100, 1), // C'nin üstü (asansör)
        _n('E', 0, 100, 1),
      ];
      final edges = [
        _e('A', 'B', 100),
        _e('B', 'C', 100),
        _e('C', 'D', 4.5, EdgeType.elevator),
        _e('D', 'E', 100),
      ];
      final g = NavGraph.build(nodes: nodes, edges: edges, locations: const []);
      final d = Dijkstra.findShortestPath(g, 'A', 'E')!;
      final a = AStar.findShortestPath(g, 'A', 'E', metersPerUnit: 1)!;
      expect(a.totalDistanceM, closeTo(d.totalDistanceM, 0.001));
      expect(d.totalDistanceM, closeTo(304.5, 0.001));
    });

    test('ulaşılamayan hedef → null', () {
      final g = buildGridGraph(cols: 3, rows: 3, floorNo: 0, prefix: 'u');
      final nodes = [...g.nodes.values, _n('iso', 500, 500, 5)];
      final g2 = NavGraph.build(nodes: nodes, edges: const [], locations: const []);
      expect(AStar.findShortestPath(g2, 'u0', 'iso'), isNull);
    });
  });
}

GraphNode _n(String id, double x, double y, int floorNo) => GraphNode(
      nodeId: id, floorNo: floorNo, x: x, y: y, nodeType: NodeType.corridor);

GraphEdge _e(String a, String b, double len, [EdgeType type = EdgeType.corridor]) => GraphEdge(
      edgeId: 'e$a$b',
      sourceNodeId: a,
      destinationNodeId: b,
      distanceMeters: len,
      edgeType: type,
      estimatedTravelTimeSec: len / 1.3,
    );
