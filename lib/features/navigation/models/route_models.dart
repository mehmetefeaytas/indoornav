/// Navigasyon sonuç ve talimat modelleri.
library;

import 'dart:ui';

import 'package:flutter/material.dart' show IconData, Icons;

import '../../../core/constants/app_constants.dart';
import '../../../core/models/models.dart';

enum InstructionType { start, walk, turnLeft, turnRight, goStraight, escalator, elevator, stairs, arrive }

class RouteInstruction {
  final InstructionType type;
  final String text;
  final double distanceM;
  final int floorNo;
  final Offset? point;

  const RouteInstruction({
    required this.type,
    required this.text,
    this.distanceM = 0,
    required this.floorNo,
    this.point,
  });

  String get icon => switch (type) {
        InstructionType.start => '🚩',
        InstructionType.walk => '🚶',
        InstructionType.turnLeft => '↰',
        InstructionType.turnRight => '↱',
        InstructionType.goStraight => '↑',
        InstructionType.escalator => '🪜',
        InstructionType.elevator => '🛗',
        InstructionType.stairs => '🪜',
        InstructionType.arrive => '📍',
      };

  IconData get iconData => switch (type) {
        InstructionType.start => Icons.flag_rounded,
        InstructionType.walk => Icons.directions_walk_rounded,
        InstructionType.turnLeft => Icons.turn_left_rounded,
        InstructionType.turnRight => Icons.turn_right_rounded,
        InstructionType.goStraight => Icons.straight_rounded,
        InstructionType.escalator => Icons.escalator_warning_rounded,
        InstructionType.elevator => Icons.elevator_rounded,
        InstructionType.stairs => Icons.stairs_rounded,
        InstructionType.arrive => Icons.place_rounded,
      };
}

class RouteResult {
  final List<String> nodeIds;
  final List<GraphEdge> edges;
  final double totalDistanceM;
  final double totalTimeSec;
  final List<int> floorSequence;
  final List<RouteInstruction> instructions;
  final String algorithm;
  final int visitedCount;
  final RoutePreference preference;

  const RouteResult({
    required this.nodeIds,
    required this.edges,
    required this.totalDistanceM,
    required this.totalTimeSec,
    required this.floorSequence,
    required this.instructions,
    required this.algorithm,
    required this.visitedCount,
    required this.preference,
  });

  int get floorChangeCount {
    var changes = 0;
    for (var i = 1; i < floorSequence.length; i++) {
      if (floorSequence[i] != floorSequence[i - 1]) changes++;
    }
    return changes;
  }

  /// Verilen katın rota poliline noktaları (SVG koordinatları).
  List<Offset> polylineOnFloor(int floorNo, NavGraph graph) {
    final pts = <Offset>[];
    for (final id in nodeIds) {
      final n = graph.nodes[id];
      if (n == null || n.floorNo != floorNo) continue;
      final p = Offset(n.x, n.y);
      if (pts.isEmpty || pts.last != p) pts.add(p);
    }
    return pts;
  }

  String get timeText {
    final min = (totalTimeSec / 60).floor();
    final sec = (totalTimeSec % 60).round();
    if (min == 0) return '$sec sn';
    return '$min dk $sec sn';
  }

  String get distanceText => totalDistanceM < 1000
      ? '${totalDistanceM.round()} m'
      : '${(totalDistanceM / 1000).toStringAsFixed(1)} km';
}
