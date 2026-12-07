/// Performans testleri (brief §13): farklı graf boyutlarında Dijkstra/A* ölçümü.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:indoornav/features/navigation/algorithm/astar.dart';
import 'package:indoornav/features/navigation/algorithm/dijkstra.dart';

import '../helpers/test_dataset.dart';

void main() {
  group('Performans', () {
    test('gerçek veri seti: Dijkstra < 50 ms', () {
      final g = loadRealGraph();
      final ids = g.nodes.keys.toList();
      expect(ids.length, greaterThan(400), reason: 'gerçek graf bekleniyor');
      final sw = Stopwatch()..start();
      final r = Dijkstra.findShortestPath(g, ids.first, ids.last);
      sw.stop();
      expect(r, isNotNull);
      // ignore: avoid_print
      print('gerçek graf (${g.nodes.length} düğüm): ${sw.elapsedMilliseconds} ms, '
          'mesafe ${r!.totalDistanceM.toStringAsFixed(1)} m');
      expect(sw.elapsedMilliseconds, lessThan(50));
    });

    test('sentetik 100×100 grid (10.000 düğüm): Dijkstra < 2000 ms', () {
      final g = buildGridGraph(cols: 100, rows: 100, floorNo: 0, prefix: 'p');
      expect(g.nodes.length, 10000);
      final sw = Stopwatch()..start();
      final r = Dijkstra.findShortestPath(g, 'p0', 'p9999');
      sw.stop();
      expect(r, isNotNull);
      expect(r!.totalDistanceM, closeTo(1980, 0.001)); // 99+99 kenar × 10 m
      // ignore: avoid_print
      print('10.000 düğümlü grid: ${sw.elapsedMilliseconds} ms');
      expect(sw.elapsedMilliseconds, lessThan(2000));
    });

    test('sentetik 100×100 grid: A* Dijkstra’dan hızlı veya eşit', () {
      final g = buildGridGraph(cols: 100, rows: 100, floorNo: 0, prefix: 's');
      final swD = Stopwatch()..start();
      final d = Dijkstra.findShortestPath(g, 's0', 's9999');
      swD.stop();
      final swA = Stopwatch()..start();
      final a = AStar.findShortestPath(g, 's0', 's9999', metersPerUnit: 10);
      swA.stop();
      expect(a!.totalDistanceM, closeTo(d!.totalDistanceM, 0.001));
      expect(a.visitedCount, lessThan(d.visitedCount),
          reason: 'sezgisel yol haritası ziyaret sayısını azaltmalı');
      // ignore: avoid_print
      print('Dijkstra: ${swD.elapsedMilliseconds} ms (${d.visitedCount} ziyaret) · '
          'A*: ${swA.elapsedMilliseconds} ms (${a.visitedCount} ziyaret)');
    });
  });
}
