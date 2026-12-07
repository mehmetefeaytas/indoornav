/// Adım adım navigasyon kontrolcüsü testleri (Faz 3).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:indoornav/core/models/models.dart';
import 'package:indoornav/features/navigation/algorithm/dijkstra.dart';
import 'package:indoornav/features/navigation/models/route_models.dart';
import 'package:indoornav/features/navigation/models/step_controller.dart';

import '../helpers/test_dataset.dart';

void main() {
  late NavGraph g;
  late RouteResultAdapter route;

  setUpAll(() {
    g = loadRealGraph();
    final a = nodeOf(g, 'KE1_store_35')!; // Adidas (-1)
    final b = nodeOf(g, 'K0_store_49A')!; // 1401 Coffee (0)
    route = RouteResultAdapter(Dijkstra.findShortestPath(g, a.nodeId, b.nodeId)!);
  });

  test('adım sayısı ve ilk adım başlangıçtır', () {
    final c = TurnByTurnController(route: route.value, graph: g);
    expect(c.stepCount, greaterThan(3));
    expect(c.index, 0);
    expect(c.isFirst, isTrue);
    expect(c.current.type, InstructionType.start);
    expect(c.nextStep, isNotNull);
    c.dispose();
  });

  test('ileri/geri gezinme sınırlarda durur', () {
    final c = TurnByTurnController(route: route.value, graph: g);
    c.previous();
    expect(c.index, 0, reason: 'ilk adımda geri gitmez');

    for (var i = 0; i < c.stepCount + 5; i++) {
      c.next();
    }
    expect(c.index, c.stepCount - 1, reason: 'son adımda durur');
    expect(c.isLast, isTrue);

    c.previous();
    expect(c.index, c.stepCount - 2);
    c.dispose();
  });

  test('goTo indeksleri sınırlar', () {
    final c = TurnByTurnController(route: route.value, graph: g);
    c.goTo(999);
    expect(c.index, c.stepCount - 1);
    c.goTo(-5);
    expect(c.index, 0);
    c.dispose();
  });

  test('kalan mesafe ilerledikçe azalır', () {
    final c = TurnByTurnController(route: route.value, graph: g);
    final first = c.remainingDistanceM;
    expect(first, greaterThan(0));

    c.next();
    c.next();
    expect(c.remainingDistanceM, lessThanOrEqualTo(first));

    for (var i = 0; i < c.stepCount; i++) {
      c.next();
    }
    expect(c.remainingDistanceM, lessThan(first));
    c.dispose();
  });

  test('rota kesimi 0..1 arasında ve ilerler', () {
    final c = TurnByTurnController(route: route.value, graph: g);
    final f0 = c.routeFraction;
    expect(f0, inInclusiveRange(0.0, 1.0));
    for (var i = 0; i < c.stepCount; i++) {
      c.next();
    }
    expect(c.routeFraction, greaterThanOrEqualTo(f0));
    expect(c.routeFraction, lessThanOrEqualTo(1.0));
    c.dispose();
  });

  test('kat geçişinde aktif kat doğru güncellenir', () {
    final c = TurnByTurnController(route: route.value, graph: g);
    final floors = <int>{};
    floors.add(c.currentFloorNo);
    for (var i = 0; i < c.stepCount; i++) {
      c.next();
      floors.add(c.currentFloorNo);
    }
    // Adidas (-1) → 1401 Coffee (0): en az iki farklı kat görülmeli.
    expect(floors.length, greaterThanOrEqualTo(2));
    expect(floors.contains(-1) || floors.contains(0), isTrue);
    c.dispose();
  });

  test('ilerleme 0..1 ve adımla artar', () {
    final c = TurnByTurnController(route: route.value, graph: g);
    expect(c.progress, closeTo(0, 0.001));
    c.next();
    expect(c.progress, greaterThan(0));
    c.goTo(c.stepCount - 1);
    expect(c.progress, closeTo(1, 0.001));
    c.dispose();
  });

  test('kalan süre rota süresini aşmaz', () {
    final c = TurnByTurnController(route: route.value, graph: g);
    expect(c.remainingTimeSec, lessThanOrEqualTo(route.value.totalTimeSec + 0.01));
    c.dispose();
  });
}

/// Test yardımcı: RouteResult sarmalayıcı (okunabilirlik).
class RouteResultAdapter {
  final RouteResult value;
  RouteResultAdapter(this.value);
}
