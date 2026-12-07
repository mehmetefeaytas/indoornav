/// QR formatı testleri (brief §13.8).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:indoornav/core/constants/app_constants.dart';

void main() {
  test('encode → decode gidiş dönüş', () {
    final code = QrFormat.encode(floorNo: -2, locationId: 'KE2_store_56');
    expect(code, 'INDOORNAV:METROPOL:FLOOR_N2:KE2_store_56');
    final d = QrFormat.decode(code);
    expect(d.floorNo, -2);
    expect(d.locationId, 'KE2_store_56');
  });

  test('pozitif kat kodlaması', () {
    final code = QrFormat.encode(floorNo: 0, locationId: 'K0_store_49A');
    expect(code, 'INDOORNAV:METROPOL:FLOOR_0:K0_store_49A');
    final d = QrFormat.decode(code);
    expect(d.floorNo, 0);
    expect(d.locationId, 'K0_store_49A');
  });

  test('yalın konum ID de kabul edilir', () {
    final d = QrFormat.decode('KE1_store_35');
    expect(d.locationId, 'KE1_store_35');
    expect(d.floorNo, -1);
    final d2 = QrFormat.decode('KE3_atm_01');
    expect(d2.locationId, 'KE3_atm_01');
    expect(d2.floorNo, -3);
  });

  test('geçersiz içerik → null', () {
    expect(QrFormat.decode('https://example.com').locationId, isNull);
    expect(QrFormat.decode('INDOORNAV:DIGER:FLOOR_1:X').locationId, isNull);
    expect(QrFormat.decode('').locationId, isNull);
    expect(QrFormat.decode('rastgele metin').locationId, isNull);
  });

  test('kat adları', () {
    expect(floorName(-3), 'P1');
    expect(floorName(-2), 'Zemin Kat');
    expect(floorName(-1), '1. Kat');
    expect(floorName(0), '2. Kat');
  });
}
