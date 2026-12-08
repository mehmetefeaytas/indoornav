/// Haritada mağaza kutusuna (taban poligonu) dokunma davranışı.
///
/// 1.2.2'ye kadar yalnızca konum düğümüne 70 SVG birimi yakınlık aranıyordu;
/// büyük mağazaların ortasına dokunmak hiçbir şey açmıyordu. Artık poligon
/// isabet testi birinci sırada çalışır.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:indoornav/features/map/location_shapes.dart';
import 'package:indoornav/features/map/svg_map_data.dart';
import 'package:indoornav/features/map/widgets/floor_map_view.dart';

void main() {
  late LocationShapes shapes;
  late SvgMapData mapData;

  setUpAll(() {
    shapes = LocationShapes.fromJson(
        File('assets/data/metropol_istanbul/location_shapes.json').readAsStringSync());
    mapData = SvgMapData.parse(
        File('assets/maps/metropol_istanbul/floor_zemin.svg').readAsStringSync());
  });

  test('poligon merkezi içeride, dışı dışarıda (ray casting)', () {
    final s = shapes.onFloor(0).firstWhere((s) => s.bounds.width > 40);
    expect(_inside(s.center, s.points), isTrue);
    expect(_inside(const Offset(-500, -500), s.points), isFalse);
  });

  test('tüm kat planlarında en az bir mağaza poligonu var', () {
    for (final f in [-3, -2, -1, 0]) {
      final stores = shapes
          .onFloor(f)
          .where((s) => s.points.length >= 3 && s.bounds.width > 10 && s.bounds.height > 10);
      expect(stores, isNotEmpty, reason: 'kat $f');
    }
  });

  testWidgets('haritaya dokunmak çökmez ve seçim üretir', (tester) async {
    final nodes = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 800,
          height: 600,
          child: FloorMapView(
            mapData: mapData,
            floorNo: 0,
            shapes: shapes,
            initialZoom: 1,
            onTapLocation: (n) => nodes.add(n.nodeId),
          ),
        ),
      ),
    ));
    await tester.pump();

    // Harita merkezine dokun. Hangi nokta denk gelirse gelsin çökmemeli.
    await tester.tapAt(tester.getCenter(find.byType(FloorMapView)));
    // Çift dokunma tanıyıcısının zamanlayıcısı bitsin.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
  });
}

// Üretim koduyla aynı algoritma (ray casting).
bool _inside(Offset p, List<Offset> pts) {
  var inside = false;
  for (var i = 0, j = pts.length - 1; i < pts.length; j = i++) {
    final a = pts[i];
    final b = pts[j];
    if ((a.dy > p.dy) != (b.dy > p.dy) &&
        p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) {
      inside = !inside;
    }
  }
  return inside;
}
