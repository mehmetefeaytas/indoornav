/// SVG çözümleyici testleri (brief §13.9): kat planı ayrıştırma + koordinat eşleme.
library;

import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:indoornav/core/constants/app_constants.dart';
import 'package:indoornav/features/map/floor_map_painter.dart';
import 'package:indoornav/features/map/svg_map_data.dart';

void main() {
  test('gerçek kat planı SVG ayrıştırılır: şekil sayısı ve boyutlar', () {
    final svg = File('assets/maps/metropol_istanbul/floor_zemin.svg').readAsStringSync();
    final data = SvgMapData.parse(svg);
    expect(data.width, 3500);
    expect(data.height, 1500);
    expect(data.shapes.length, greaterThan(50), reason: 'Zemin kat dolu bir plan');
    // ilk şekil çizilebilir olmalı (fill veya stroke var)
    expect(data.shapes.first.fill != null || data.shapes.first.stroke != null, isTrue);
  });

  test('dört kat planı da ayrıştırılır', () {
    for (final f in ['floor_p1.svg', 'floor_zemin.svg', 'floor_1kat.svg', 'floor_2kat.svg']) {
      final svg = File('assets/maps/metropol_istanbul/$f').readAsStringSync();
      final data = SvgMapData.parse(svg);
      expect(data.shapes, isNotEmpty, reason: '$f boş olmamalı');
      expect(data.width, 3500);
      expect(data.height, 1500);
    }
  });

  test('path komutları: M/L/H/V/Z dikdörtgeni doğru bbox verir', () {
    const svg = '<svg width="3500px" height="1500px" viewBox="0 0 3500 1500">'
        '<path id="t" fill="#545454" d="M2425.5,863.9h-74.3v-76h74.3V863.9z"/></svg>';
    final data = SvgMapData.parse(svg);
    expect(data.shapes, hasLength(1));
    final bounds = data.shapes.first.path.getBounds();
    expect(bounds.left, closeTo(2351.2, 0.1));
    expect(bounds.top, closeTo(787.9, 0.1));
    expect(bounds.width, closeTo(74.3, 0.1));
    expect(bounds.height, closeTo(76, 0.1));
  });

  test('eğri komutları (C/S/Q/T) ayrıştırılır', () {
    const svg = '<svg width="3500px" height="1500px">'
        '<path fill="#161616" d="M1132.5,1195.2c4,0,7.3,3.3,7.3,7.3s-3.3,7.3-7.3,7.3'
        's-3.3-3.3-7.3-7.3C1125.3,1198.4,1128.6,1195.2,1132.5,1195.2z"/></svg>';
    final data = SvgMapData.parse(svg);
    expect(data.shapes, hasLength(1));
    final b = data.shapes.first.path.getBounds();
    expect(b.width, greaterThan(0));
    expect(b.height, greaterThan(0));
  });

  test('polygon ve rect ayrıştırılır', () {
    const svg = '<svg width="3500px" height="1500px">'
        '<rect id="r" x="100" y="200" width="50" height="30" fill="#C9C9C9"/>'
        '<polygon id="p" points="10,10 20,10 15,20" fill="#D3D3D3"/></svg>';
    final data = SvgMapData.parse(svg);
    expect(data.shapes, hasLength(2));
    expect(data.shapes[0].path.getBounds().width, 50);
    expect(data.shapes[1].path.getBounds().height, closeTo(10, 0.001));
  });

  test('ekran ↔ SVG koordinat dönüşümü (fit-contain)', () {
    final mapData = SvgMapData(const [], 3500, 1500);
    const size = Size(700, 300);
    final svg = FloorMapPainter.screenToSvg(size, mapData, const Offset(350, 150));
    expect(svg.dx, closeTo(1750, 0.001));
    expect(svg.dy, closeTo(750, 0.001));
    // sol üst köşe
    final corner = FloorMapPainter.screenToSvg(size, mapData, Offset.zero);
    expect(corner.dx, closeTo(0, 0.001));
    expect(corner.dy, closeTo(0, 0.001));
  });

  test('normalize koordinat kuralı: x/3500, y/1500', () {
    expect(1750 / NavConstants.svgWidth, 0.5);
    expect(750 / NavConstants.svgHeight, 0.5);
  });
}
