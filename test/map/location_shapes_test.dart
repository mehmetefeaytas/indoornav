/// Mağaza/hizmet taban poligonları testleri (Faz 2).
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:indoornav/features/map/location_shapes.dart';

void main() {
  late LocationShapes shapes;

  setUpAll(() {
    final raw = File('assets/data/metropol_istanbul/location_shapes.json').readAsStringSync();
    shapes = LocationShapes.fromJson(raw);
  });

  test('233 konumun tamamı poligon olarak çözümlenir', () {
    expect(shapes.byId.length, 233);
    var total = 0;
    for (final f in [-3, -2, -1, 0]) {
      total += shapes.onFloor(f).length;
    }
    expect(total, 233, reason: 'her şekil bir kata ait olmalı');
  });

  test('her kat için poligonlar mevcut', () {
    for (final f in [-3, -2, -1, 0]) {
      expect(shapes.onFloor(f), isNotEmpty, reason: 'kat $f boş olmamalı');
    }
  });

  test('poligonlar geçerli sınırlar ve SVG sınırları içinde', () {
    for (final s in shapes.byId.values) {
      expect(s.points.length, greaterThanOrEqualTo(3));
      final b = s.bounds;
      expect(b.width, greaterThan(0));
      expect(b.height, greaterThan(0));
      expect(b.left, greaterThanOrEqualTo(-1));
      expect(b.top, greaterThanOrEqualTo(-1));
      expect(b.right, lessThanOrEqualTo(3501));
      expect(b.bottom, lessThanOrEqualTo(1501));
    }
  });

  test('path oluşturma taban sınırlarıyla uyumlu', () {
    final s = shapes.byId.values.first;
    final bounds = s.toPath().getBounds();
    expect(bounds.left, closeTo(s.bounds.left, 0.1));
    expect(bounds.width, closeTo(s.bounds.width, 0.1));
  });

  test('bilinen bir mağaza (Adidas) poligonu vardır', () {
    final adidas = shapes.byId.values.where((s) => s.locationId == 'KE1_store_35');
    expect(adidas, hasLength(1));
    expect(adidas.first.floorNo, -1);
  });

  test('bilinmeyen konum için boş kat listesi döner', () {
    expect(shapes.onFloor(99), isEmpty);
    expect(shapes.byId['yok_boyle_bir_id'], isNull);
  });
}
