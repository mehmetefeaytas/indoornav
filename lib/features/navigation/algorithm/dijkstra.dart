/// Dijkstra en kısa yol algoritması — öncelik kuyruğu ile O((V+E) log V).
/// Hazır harita/navigation servisi kullanılmaz; algoritma bu projede yazılmıştır.
library;

import '../../../core/constants/app_constants.dart';
import '../../../core/models/models.dart';
import '../models/route_models.dart';
import 'priority_queue.dart';
import 'route_builder.dart';

class Dijkstra {
  /// Başlangıç düğümünden hedef düğüme en kısa yolu bulur.
  /// Ulaşılamıyorsa null döner. Başlangıç == hedef ise tek düğümlük rota döner.
  static RouteResult? findShortestPath(
    NavGraph graph,
    String startNodeId,
    String endNodeId, {
    RoutePreference pref = RoutePreference.shortest,
  }) {
    if (!graph.nodes.containsKey(startNodeId) || !graph.nodes.containsKey(endNodeId)) {
      return null;
    }
    if (startNodeId == endNodeId) {
      return RouteBuilder.build(
        graph: graph,
        startNodeId: startNodeId,
        endNodeId: endNodeId,
        dist: {startNodeId: 0},
        prev: {},
        algorithm: 'dijkstra',
        pref: pref,
        visitedCount: 1,
      );
    }

    final dist = <String, double>{startNodeId: 0};
    final prev = <String, String>{};
    final settled = <String>{};
    final pq = PriorityQueue<String>();
    pq.add(startNodeId, 0);
    var visited = 0;

    while (pq.isNotEmpty) {
      final u = pq.pop();
      if (settled.contains(u)) continue; // bayat kuyruk kaydı (lazy deletion)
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
          pq.add(v, nd);
        }
      }
    }

    return RouteBuilder.build(
      graph: graph,
      startNodeId: startNodeId,
      endNodeId: endNodeId,
      dist: dist,
      prev: prev,
      algorithm: 'dijkstra',
      pref: pref,
      visitedCount: visited,
    );
  }
}
