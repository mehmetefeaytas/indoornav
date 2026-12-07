/// A* algoritması — Dijkstra ile karşılaştırma ve ileri geliştirme için.
///
/// Sezgisel (admissible): aynı katta Öklid mesafesi (metre) +
/// kat farkı kadar minimum dikey mesafe (kat yüksekliği × kat sayısı).
/// Her iki bileşen de gerçek kalan maliyetin alt sınırıdır → optimal sonuç.
library;

import 'dart:math' as math;

import '../../../core/constants/app_constants.dart';
import '../../../core/models/models.dart';
import '../models/route_models.dart';
import 'priority_queue.dart';
import 'route_builder.dart';

class AStar {
  static RouteResult? findShortestPath(
    NavGraph graph,
    String startNodeId,
    String endNodeId, {
    RoutePreference pref = RoutePreference.shortest,
    double? metersPerUnit,
  }) {
    if (!graph.nodes.containsKey(startNodeId) || !graph.nodes.containsKey(endNodeId)) {
      return null;
    }
    final goal = graph.nodes[endNodeId]!;
    final mpu = metersPerUnit ?? 0.17; // kalibrasyon: docs → graph_meta.json

    double h(GraphNode n) {
      final dx = n.x - goal.x;
      final dy = n.y - goal.y;
      final horizontal = math.sqrt(dx * dx + dy * dy) * mpu;
      final vertical = (n.floorNo - goal.floorNo).abs() * NavConstants.floorHeightM;
      return horizontal + vertical;
    }

    final dist = <String, double>{startNodeId: 0};
    final prev = <String, String>{};
    final settled = <String>{};
    final pq = PriorityQueue<String>();
    pq.add(startNodeId, h(graph.nodes[startNodeId]!));
    var visited = 0;

    while (pq.isNotEmpty) {
      final u = pq.pop();
      if (settled.contains(u)) continue;
      settled.add(u);
      visited++;
      if (u == endNodeId) break;

      for (final e in graph.edgesOf(u)) {
        final w = graph.edgeWeight(e, pref);
        if (w == null) continue;
        final v = e.sourceNodeId == u ? e.destinationNodeId : e.sourceNodeId;
        if (settled.contains(v)) continue;
        final nd = dist[u]! + w;
        if (nd < (dist[v] ?? double.infinity)) {
          dist[v] = nd;
          prev[v] = u;
          pq.add(v, nd + h(graph.nodes[v]!));
        }
      }
    }

    return RouteBuilder.build(
      graph: graph,
      startNodeId: startNodeId,
      endNodeId: endNodeId,
      dist: dist,
      prev: prev,
      algorithm: 'astar',
      pref: pref,
      visitedCount: visited,
    );
  }
}
