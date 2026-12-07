/// Logo paketi testleri (Faz 5).
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:indoornav/shared/widgets/place_logo.dart';

void main() {
  late LogoIndex index;

  setUpAll(() {
    final raw = File('assets/data/metropol_istanbul/logo_index.json').readAsStringSync();
    index = LogoIndex.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  });

  test('217 yerin logosu paket içinde tanımlı', () {
    expect(index.count, 217);
  });

  test('her logo dosyası diskte mevcut', () {
    var missing = 0;
    for (final path in index.byPlaceId.values) {
      if (!File(path).existsSync()) missing++;
    }
    expect(missing, 0, reason: 'asset yolu diskte bulunmalı');
  });

  test('bilinen mağaza logosu çözümlenir', () {
    expect(index.pathFor('place_1Hppy5aA9e'), isNotNull); // Accessorize
    expect(index.pathFor('place_Tx0k2kc96T'), contains('assets/logos/')); // Adidas
  });

  test('bilinmeyen yer için null döner (kategori avatarına düşer)', () {
    expect(index.pathFor('place_yok'), isNull);
  });

  test('bozuk/eksik indeks güvenli boş küme üretir', () {
    final empty = LogoIndex.fromJson({'entries': {'a': null, 'b': 'metin'}});
    expect(empty.count, 0);
  });
}
