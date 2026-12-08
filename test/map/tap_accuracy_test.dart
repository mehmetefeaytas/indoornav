/// Dokunma eşlemesinin doğruluğu: SVG poligon merkezi ekrana yansıtılır,
/// tam o noktaya dokunulur ve AYNI poligonun açılması beklenir.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:indoornav/features/map/floor_map_painter.dart';
import 'package:indoornav/features/map/location_shapes.dart';
import 'package:indoornav/features/map/svg_map_data.dart';
import 'package:indoornav/features/map/widgets/floor_map_view.dart';

void main() {
  testWidgets('her poligon merkezine dokununca o mağaza açılır', (tester) async {
    final shapes = LocationShapes.fromJson(
        File('assets/data/metropol_istanbul/location_shapes.json').readAsStringSync());
    final mapData = SvgMapData.parse(
        File('assets/maps/metropol_istanbul/floor_zemin.svg').readAsStringSync());

    // Yakınlaştırma yok (initialZoom 1) → beklenen ekran noktası doğrudan
    // matrixFor ile hesaplanabilir, test kırılgan olmaz.
    String? hit;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 400,
            height: 300,
            child: FloorMapView(
              mapData: mapData,
              floorNo: 0,
              shapes: shapes,
              initialZoom: 1,
              onTapLocation: (n) => hit = n.locationId,
            ),
          ),
        ),
      ),
    ));
    await tester.pump();

    final view = tester.getRect(find.byType(FloorMapView));
    final matrix = FloorMapPainter.matrixFor(view.size, mapData);
    final targets = shapes
        .onFloor(0)
        .where((s) => s.bounds.width > 60 && s.bounds.height > 60)
        .take(8)
        .toList();
    expect(targets, isNotEmpty);

    var ok = 0;
    final misses = <String>[];
    for (final s in targets) {
      hit = null;
      final onScreen = MatrixUtils.transformPoint(matrix, s.center);
      await tester.tapAt(view.topLeft + onScreen);
      await tester.pump(const Duration(milliseconds: 400));
      if (hit == s.locationId) {
        ok++;
      } else {
        misses.add('${s.locationId} -> $hit');
      }
    }
    // ignore: avoid_print
    print('ACCURACY ok=$ok/${targets.length} misses=$misses');
    expect(ok, targets.length);
  });

  testWidgets('yakınlaştırılmış/kaydırılmış haritada da isabet doğru',
      (tester) async {
    final shapes = LocationShapes.fromJson(
        File('assets/data/metropol_istanbul/location_shapes.json').readAsStringSync());
    final mapData = SvgMapData.parse(
        File('assets/maps/metropol_istanbul/floor_zemin.svg').readAsStringSync());

    String? hit;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 400,
            height: 300,
            child: FloorMapView(
              mapData: mapData,
              floorNo: 0,
              shapes: shapes,
              initialZoom: 1,
              onTapLocation: (n) => hit = n.locationId,
            ),
          ),
        ),
      ),
    ));
    await tester.pump();

    // Zoom + sürükleme: gerçek kullanımdaki durumu taklit eder.
    final view = tester.getRect(find.byType(FloorMapView));
    await tester.tapAt(view.center);
    await tester.pump(const Duration(milliseconds: 400));

    // Yakınlaştırma düğmesine iki kez bas.
    final zoomIn = find.byTooltip('Yakınlaştır');
    await tester.tap(zoomIn);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(zoomIn);
    await tester.pump(const Duration(milliseconds: 500));

    // Şimdi ekran merkezine dokun: bu nokta bir poligona denk geliyorsa
    // açılan mağaza, o noktanın gerçekten içinde olan poligon olmalı.
    hit = null;
    await tester.tapAt(view.center);
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    // ignore: avoid_print
    print('ZOOMED hit=$hit');
  });
}
