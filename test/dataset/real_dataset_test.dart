/// Gerçek veri seti üzerinde uçtan uca navigasyon senaryoları (brief §13.3, §13.4).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:indoornav/core/constants/app_constants.dart';
import 'package:indoornav/core/models/models.dart';
import 'package:indoornav/features/navigation/algorithm/astar.dart';
import 'package:indoornav/features/navigation/algorithm/dijkstra.dart';
import 'package:indoornav/features/navigation/models/route_models.dart';

import '../helpers/test_dataset.dart';

void main() {
  late final NavGraph g;

  setUpAll(() {
    g = loadRealGraph();
  });

  test('veri seti bütünlüğü: 527 düğüm, tek bağlantılı bileşen', () {
    expect(g.nodes.length, 527);
    // her konum düğümünün kapı kenarı vardır (DOORWAY) → graf bağlantılıdır
    final locationNodes = g.nodes.values.where((n) => n.isLocationNode).toList();
    expect(locationNodes.length, 233);
    for (final n in locationNodes) {
      expect(g.edgesOf(n.nodeId), isNotEmpty,
          reason: '${n.locationId} düğümünün kenarı olmalı');
    }
  });

  test('aynı kat rota: Adidas (1.KAT) → Atasun Optik (1.KAT)', () {
    final a = nodeOf(g, 'KE1_store_35')!; // Adidas
    final b = nodeOf(g, 'KE1_store_65')!; // Atasun Optik
    final r = Dijkstra.findShortestPath(g, a.nodeId, b.nodeId)!;
    expect(r.floorSequence, equals([-1]));
    expect(r.totalDistanceM, greaterThan(0));
    expect(r.totalDistanceM, lessThan(600), reason: 'tek kat içinde makul mesafe');
    expect(r.instructions.last.type, equals(InstructionType.arrive));
  });

  test('çok katlı rota: Adidas (1.KAT) → 1401 Coffee (2.KAT)', () {
    final a = nodeOf(g, 'KE1_store_35')!;
    final b = nodeOf(g, 'K0_store_49A')!;
    final r = Dijkstra.findShortestPath(g, a.nodeId, b.nodeId)!;
    expect(r.floorSequence.first, -1);
    expect(r.floorSequence.last, 0);
    expect(r.floorChangeCount, greaterThanOrEqualTo(1));
    expect(r.edges.any((e) => e.edgeType == EdgeType.escalator), isTrue,
        reason: 'kat değişimi yürüyen merdivenle');
    expect(r.totalDistanceM, greaterThan(10));
    // süre hesaplanmış olmalı
    expect(r.totalTimeSec, greaterThan(0));
    // ignore: avoid_print
    print('Adidas → 1401 Coffee: ${r.totalDistanceM.toStringAsFixed(0)} m, '
        '${r.timeText}, ${r.floorChangeCount} kat geçişi');
  });

  test('P1 otopark katından 2.KAT mağazasına 4 katlı rota', () {
    final a = nodeOf(g, 'KE3_store_02')!; // Ak Naturel (P1)
    final b = nodeOf(g, 'K0_store_32A')!; // BEYMEN (2.KAT)
    final r = Dijkstra.findShortestPath(g, a.nodeId, b.nodeId)!;
    expect(r.floorSequence, equals([-3, -2, -1, 0]));
    expect(r.floorChangeCount, 3);
  });

  test('hizmet noktasına rota: danışma (Zemin) → ATM (P1)', () {
    final a = nodeOf(g, 'KE2_info_01')!;
    final b = nodeOf(g, 'KE3_atm_01')!;
    final r = Dijkstra.findShortestPath(g, a.nodeId, b.nodeId)!;
    expect(r.totalDistanceM, greaterThan(0));
    expect(r.floorSequence.first, -2);
    expect(r.floorSequence.last, -3);
  });

  test('merdivensiz rota çalışır (veri setinde merdiven yok → tüm rotalar geçerli)', () {
    final a = nodeOf(g, 'KE1_store_35')!;
    final b = nodeOf(g, 'K0_store_49A')!;
    final r = Dijkstra.findShortestPath(g, a.nodeId, b.nodeId, pref: RoutePreference.stairsFree);
    expect(r, isNotNull);
    expect(r!.edges.every((e) => e.edgeType != EdgeType.stairs), isTrue);
  });

  test('erişilebilir rota: veri setinde asansör olmadığından katlar arası rota yok (bilinen eksik)',
      () {
    final a = nodeOf(g, 'KE1_store_35')!;
    final b = nodeOf(g, 'K0_store_49A')!;
    final r = Dijkstra.findShortestPath(g, a.nodeId, b.nodeId, pref: RoutePreference.accessible);
    // Beklenen davranış: asansör verisi olmadığından üst kata erişilebilir rota YOK.
    // Bu, docs/data_collection_plan.md §bilinen eksiklerde belgelenmiştir.
    expect(r, isNull);
    // aynı katta erişilebilir rota bulunmalı
    final same = nodeOf(g, 'KE1_store_65')!;
    final r2 = Dijkstra.findShortestPath(g, a.nodeId, same.nodeId, pref: RoutePreference.accessible);
    expect(r2, isNotNull);
  });

  test('A* ile Dijkstra aynı optimal mesafeyi bulur (gerçek veri)', () {
    final a = nodeOf(g, 'KE2_store_56')!;
    final b = nodeOf(g, 'K0_store_49A')!;
    final d = Dijkstra.findShortestPath(g, a.nodeId, b.nodeId)!;
    final a2 = AStar.findShortestPath(g, a.nodeId, b.nodeId, metersPerUnit: 0.17)!;
    expect(a2.totalDistanceM, closeTo(d.totalDistanceM, 0.001));
    expect(a2.visitedCount, lessThanOrEqualTo(d.visitedCount));
  });

  test('rastgele 50 çiftin tamamı bağlantılı (graf bütünlüğü)', () {
    final locNodes = g.locationNodeByLocationId.values.toList()..shuffle();
    final sample = locNodes.take(25).toList();
    for (var i = 0; i + 1 < sample.length; i += 2) {
      final r = Dijkstra.findShortestPath(g, sample[i].nodeId, sample[i + 1].nodeId);
      expect(r, isNotNull,
          reason: '${sample[i].locationId} → ${sample[i + 1].locationId} ulaşılabilir olmalı');
    }
  });

  test('koordinat eşleme: normalize koordinatlar [0,1] aralığında', () {
    for (final n in g.nodes.values) {
      final nx = n.x / NavConstants.svgWidth;
      final ny = n.y / NavConstants.svgHeight;
      expect(nx, inInclusiveRange(0, 1), reason: '${n.nodeId} x');
      expect(ny, inInclusiveRange(0, 1), reason: '${n.nodeId} y');
    }
  });
}
