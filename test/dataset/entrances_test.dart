/// Giriş/çıkış noktaları: veri seti tutarlılığı ve rota entegrasyonu.
///
/// Girişler resmî kat planındaki giriş oklarından türetilir (bkz.
/// tools/data_pipeline/extract_entrances.mjs). Bu test üç şeyi kilitler:
///  1) her giriş gerçek bir graf düğümüne bağlı,
///  2) düğüm aynı katta ve yürünebilir,
///  3) girişten hedefe rota gerçekten hesaplanıyor.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:indoornav/core/constants/app_constants.dart';
import 'package:indoornav/core/constants/app_constants.dart' show NodeType;
import 'package:indoornav/features/navigation/algorithm/dijkstra.dart';

import '../helpers/test_dataset.dart';

void main() {
  final bundle = loadRealBundle();
  final graph = loadRealGraph();

  test('entrances.json: 8 giriş/çıkış, dört katta da var', () {
    expect(bundle.entrances.length, 8);
    final floors = bundle.entrances.map((e) => e.floorNo).toSet();
    expect(floors, {0, -1, -2, -3});

    // Her katta en az bir giriş; zemin ve P1'de üçer tane.
    final perFloor = <int, int>{};
    for (final e in bundle.entrances) {
      perFloor[e.floorNo] = (perFloor[e.floorNo] ?? 0) + 1;
    }
    expect(perFloor[-2], 3); // Zemin Kat
    expect(perFloor[-3], 3); // P1
  });

  test('her giriş yürünebilir bir düğüme bağlı ve aynı katta', () {
    for (final e in bundle.entrances) {
      final node = graph.nodes[e.nodeId];
      expect(node, isNotNull, reason: '${e.entranceId} → ${e.nodeId} grafta yok');
      expect(node!.floorNo, e.floorNo, reason: '${e.entranceId} kat uyuşmuyor');
      expect(
        node.nodeType == NodeType.corridor || node.nodeType == NodeType.junction,
        isTrue,
        reason: '${e.nodeId} yürünebilir düğüm değil (${node.nodeType.name})',
      );
      // Ok ile bağlandığı düğüm arasındaki mesafe makul olmalı (≤ 100 birim ≈ 17 m).
      final d = ((node.x - e.x) * (node.x - e.x) + (node.y - e.y) * (node.y - e.y));
      expect(d, lessThanOrEqualTo(100 * 100), reason: '${e.entranceId} düğümden çok uzak');
    }
  });

  test('kaynak işaretli: adlar türetilmiş, saha doğrulaması bekliyor', () {
    for (final e in bundle.entrances) {
      expect(e.verificationStatus, 'derived');
      expect(e.name, isNotEmpty);
      expect(e.floorText, isNotEmpty);
    }
  });

  test('girişten mağazaya ve mağazadan girişe rota hesaplanır', () {
    final entrance = bundle.entrances.firstWhere((e) => e.floorNo == -2);
    final startNode = graph.nodes[entrance.nodeId]!;

    // Zemin kattaki ilk mağaza konum düğümü.
    final target = graph.nodes.values.firstWhere(
      (n) => n.floorNo == -2 && n.locationId != null && n.nodeId != startNode.nodeId,
    );

    final out = Dijkstra.findShortestPath(graph, startNode.nodeId, target.nodeId);
    expect(out, isNotNull, reason: 'girişten mağazaya rota yok');
    expect(out!.totalDistanceM, greaterThan(0));
    expect(out.instructions, isNotEmpty);

    // Ters yön: mağazadan çıkışa ("girişe/çıkışa git").
    final back = Dijkstra.findShortestPath(graph, target.nodeId, startNode.nodeId);
    expect(back, isNotNull);
    expect(back!.totalDistanceM, closeTo(out.totalDistanceM, 1.0));
  });

  test('entrances.json kaynak alanlarını taşır (izlenebilirlik)', () {
    final raw = jsonDecode(
        File('assets/data/metropol_istanbul/entrances.json').readAsStringSync()) as Map<String, dynamic>;
    expect(raw['generator'], 'tools/data_pipeline/extract_entrances.mjs');
    expect((raw['source'] as String), contains('svg'));
    expect(raw['method'], isNotNull);
    expect((raw['counts'] as Map)['total'], bundle.entrances.length);
  });
}
