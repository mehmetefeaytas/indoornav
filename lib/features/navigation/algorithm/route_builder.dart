/// Rota sonuç nesnesi kurucu: düğüm yolundan mesafe/süre/talimat üretir.
/// Dijkstra ve A* ortak kullanır.
library;

import 'dart:math' as math;
import 'dart:ui';

import '../../../core/constants/app_constants.dart';
import '../../../core/models/models.dart';
import '../models/route_models.dart';

class RouteBuilder {
  /// dist[] ve prev[] üzerinden düğüm yolunu ve sonuç nesnesini üretir.
  static RouteResult? build({
    required NavGraph graph,
    required String startNodeId,
    required String endNodeId,
    required Map<String, double> dist,
    required Map<String, String> prev,
    required String algorithm,
    required RoutePreference pref,
    required int visitedCount,
  }) {
    if (!dist.containsKey(endNodeId)) return null;
    final path = <String>[];
    var cur = endNodeId;
    while (cur != startNodeId) {
      path.add(cur);
      final p = prev[cur];
      if (p == null) return null;
      cur = p;
    }
    path.add(startNodeId);
    final nodeIds = path.reversed.toList();

    // kenarlar
    final edges = <GraphEdge>[];
    for (var i = 0; i + 1 < nodeIds.length; i++) {
      final e = _edgeBetween(graph, nodeIds[i], nodeIds[i + 1]);
      if (e != null) edges.add(e);
    }

    final totalDist = dist[endNodeId]!;
    var totalTime = 0.0;
    for (final e in edges) {
      totalTime += e.estimatedTravelTimeSec > 0
          ? e.estimatedTravelTimeSec
          : e.distanceMeters / NavConstants.walkSpeedMps;
    }

    final floors = <int>[];
    for (final id in nodeIds) {
      final f = graph.nodes[id]?.floorNo;
      if (f != null && (floors.isEmpty || floors.last != f)) floors.add(f);
    }

    return RouteResult(
      nodeIds: nodeIds,
      edges: edges,
      totalDistanceM: totalDist,
      totalTimeSec: totalTime,
      floorSequence: floors,
      instructions: buildInstructions(graph, nodeIds, edges),
      algorithm: algorithm,
      visitedCount: visitedCount,
      preference: pref,
    );
  }

  static GraphEdge? _edgeBetween(NavGraph graph, String a, String b) {
    for (final e in graph.edgesOf(a)) {
      final other = e.sourceNodeId == a ? e.destinationNodeId : e.sourceNodeId;
      if (other == b) return e;
    }
    return null;
  }

  /// Graf bağlantılarından türetilen yönlendirme talimatları (brief §8).
  static List<RouteInstruction> buildInstructions(
    NavGraph graph,
    List<String> nodeIds,
    List<GraphEdge> edges,
  ) {
    final out = <RouteInstruction>[];
    if (nodeIds.isEmpty) return out;

    final startNode = graph.nodes[nodeIds.first];
    final endNode = graph.nodes[nodeIds.last];
    final startName = startNode?.name ?? startNode?.locationId ?? 'Başlangıç';
    final endName = endNode?.name ?? endNode?.locationId ?? 'Hedef';

    out.add(RouteInstruction(
      type: InstructionType.start,
      text: 'Başlangıç: $startName (${floorName(startNode?.floorNo ?? 0)})',
      floorNo: startNode?.floorNo ?? 0,
      point: startNode == null ? null : Offset(startNode.x, startNode.y),
    ));

    var walkDist = 0.0;
    var currentFloor = startNode?.floorNo ?? 0;
    Offset? lastPoint = startNode == null ? null : Offset(startNode.x, startNode.y);
    // "ilerleyin" talimatının BAŞLANGIÇ noktası. `lastPoint` yürüyüş
    // ilerledikçe güncellendiği için son talimatta bitiş noktası yazılıyor,
    // "buradasın" işareti kullanıcı daha yürümeden hedefe atlıyordu.
    Offset? walkStart = lastPoint;

    for (var i = 0; i < edges.length; i++) {
      final e = edges[i];
      final toId = e.sourceNodeId == nodeIds[i] ? e.destinationNodeId : e.sourceNodeId;
      final to = graph.nodes[toId];
      if (to == null) continue;
      final p = Offset(to.x, to.y);

      if (e.edgeType.isVertical) {
        if (walkDist > 0.5) {
          out.add(RouteInstruction(
            type: InstructionType.walk,
            text: '${_m(walkDist)} ilerleyin',
            distanceM: walkDist,
            floorNo: currentFloor,
            point: walkStart,
          ));
          walkDist = 0;
        }
        final up = to.floorNo > currentFloor;
        final verb = up ? 'çıkın' : 'inin';
        final type = switch (e.edgeType) {
          EdgeType.escalator => InstructionType.escalator,
          EdgeType.elevator => InstructionType.elevator,
          EdgeType.stairs => InstructionType.stairs,
          _ => InstructionType.walk,
        };
        final tool = switch (e.edgeType) {
          EdgeType.escalator => 'Yürüyen merdivenle',
          EdgeType.elevator => 'Asansörle',
          EdgeType.stairs => 'Merdivenle',
          _ => '',
        };
        out.add(RouteInstruction(
          type: type,
          text: '$tool ${floorName(to.floorNo)} katına $verb',
          floorNo: to.floorNo,
          point: p,
        ));
        currentFloor = to.floorNo;
        lastPoint = p;
        walkStart = p;
        continue;
      }

      // aynı katta yürüyüş
      if (to.floorNo == currentFloor) {
        walkDist += e.distanceMeters;
        // dönüş kontrolü: bir sonraki kenar aynı kattaysa yön değişimi hesapla
        final nextEdge = i + 1 < edges.length ? edges[i + 1] : null;
        if (nextEdge != null && !nextEdge.edgeType.isVertical) {
          final nextToId = nextEdge.sourceNodeId == toId
              ? nextEdge.destinationNodeId
              : nextEdge.sourceNodeId;
          final nextTo = graph.nodes[nextToId];
          if (nextTo != null && nextTo.floorNo == currentFloor && lastPoint != null) {
            final turn = _turnDirection(lastPoint, p, Offset(nextTo.x, nextTo.y));
            if (turn != _Turn.straight) {
              if (walkDist > 0.5) {
                out.add(RouteInstruction(
                  type: InstructionType.walk,
                  text: '${_m(walkDist)} ilerleyin',
                  distanceM: walkDist,
                  floorNo: currentFloor,
                  point: walkStart,
                ));
              }
              out.add(RouteInstruction(
                type: turn == _Turn.left ? InstructionType.turnLeft : InstructionType.turnRight,
                text: turn == _Turn.left ? 'Sola dönün' : 'Sağa dönün',
                floorNo: currentFloor,
                point: p,
              ));
              walkDist = 0;
              walkStart = p;
            }
          }
        }
        lastPoint = p;
      }
    }
    if (walkDist > 0.5) {
      out.add(RouteInstruction(
        type: InstructionType.walk,
        text: '${_m(walkDist)} ilerleyin',
        distanceM: walkDist,
        floorNo: currentFloor,
        point: walkStart,
      ));
    }
    out.add(RouteInstruction(
      type: InstructionType.arrive,
      text: 'Hedefe ulaştınız: $endName (${floorName(currentFloor)})',
      floorNo: currentFloor,
      point: endNode == null ? null : Offset(endNode.x, endNode.y),
    ));
    return out;
  }

  static String _m(double v) => '${v.round()} m';

  /// Üç noktadan dönüş yönü (ekran koordinatları, y aşağı).
  static _Turn _turnDirection(Offset a, Offset b, Offset c) {
    final b1 = math.atan2(b.dy - a.dy, b.dx - a.dx);
    final b2 = math.atan2(c.dy - b.dy, c.dx - b.dx);
    var delta = b2 - b1;
    while (delta > math.pi) {
      delta -= 2 * math.pi;
    }
    while (delta < -math.pi) {
      delta += 2 * math.pi;
    }
    const threshold = math.pi / 6; // 30°
    if (delta.abs() < threshold) return _Turn.straight;
    return delta > 0 ? _Turn.right : _Turn.left;
  }
}

enum _Turn { left, right, straight }
