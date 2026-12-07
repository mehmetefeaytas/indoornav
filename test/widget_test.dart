/// Uçtan uca widget testleri: uygulama açılır, veri seti SQLite'a import edilir,
/// ana ekran gerçek veriyle render olur; QR ile konum atama; rota oluşturma.
/// Not: Gerçek I/O içeren adımlar `tester.runAsync` içinde çalıştırılır
/// (testWidgets FakeAsync bölgesinde gerçek event-loop beklemez).
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:indoornav/app_state.dart';
import 'package:indoornav/features/home/home_screen.dart';
import 'package:indoornav/features/map/map_screen.dart' show FloorMapCache;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // iCloud senkronlu proje klasöründe SQLite "disk I/O error" verebiliyor;
    // testler veritabanını sistem geçici dizininde tutar (deterministik).
    await databaseFactory.setDatabasesPath(
      Directory.systemTemp.createTempSync('indoornav_test_').path,
    );
  });

  Future<AppState> freshState() async {
    final dir = await databaseFactory.getDatabasesPath();
    final dbPath = p.join(dir, 'indoornav.db');
    if (await databaseFactory.databaseExists(dbPath)) {
      await databaseFactory.deleteDatabase(dbPath);
    }
    final state = AppState();
    await state.initialize();
    expect(state.ready, isTrue, reason: state.loadError ?? 'yüklenmeli');
    return state;
  }

  Widget app(AppState state) => MaterialApp(
        home: ListenableBuilder(
          listenable: state,
          builder: (_, _) => HomeScreen(state: state),
        ),
      );

  testWidgets('ana ekran: veri import edilir ve gerçek içerikle açılır', (tester) async {
    final state = await tester.runAsync(freshState);
    expect(state, isNotNull);
    expect(state!.floors.length, 4);
    expect(state.places.length, 217);
    expect(state.graph!.nodes.length, 527);
    expect(state.entrances.length, 8); // giriş/çıkış noktaları (plandan türetildi)

    await tester.pumpWidget(app(state));
    await tester.pumpAndSettle();

    expect(find.text('INDOORNAV'), findsOneWidget);
    expect(find.text('Çevrimdışı'), findsOneWidget);
    expect(find.text('Hedef'), findsOneWidget);
    expect(find.text('Giriş / Çıkış'), findsOneWidget);
    expect(find.text('Rota Oluştur'), findsOneWidget);

    // "Kategoriler" bölümü ilk ekranın altında kalır: listeyi kaydır.
    await tester.scrollUntilVisible(
      find.text('Kategoriler'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Kategoriler'), findsOneWidget);

    state.dispose();
  });

  testWidgets('QR ile konum: Adidas başlangıç olarak atanır (offline eşleştirme)',
      (tester) async {
    final state = await tester.runAsync(freshState);
    expect(state, isNotNull);

    // QR içeriği → SQLite eşleştirme → kullanıcı konumu
    final ok = await tester.runAsync(
        () => state!.setLocationFromQr('INDOORNAV:METROPOL:FLOOR_N1:KE1_store_35'));
    expect(ok, isTrue);
    expect(state!.userNode, isNotNull);
    expect(state.userNode!.locationId, 'KE1_store_35');
    expect(state.userNode!.floorNo, -1);
    expect(state.selectedStart?.name, 'Adidas');

    await tester.pumpWidget(app(state));
    await tester.pumpAndSettle();
    expect(find.text('Adidas'), findsOneWidget);

    state.dispose();
  });

  testWidgets('rota: Adidas → 1401 Coffee navigasyon ekranı açılır', (tester) async {
    final state = await tester.runAsync(freshState);
    expect(state, isNotNull);
    final s = state!;

    final adidas = s.places.firstWhere((p) => p.locationIds.contains('KE1_store_35'));
    final coffee = s.places.firstWhere((p) => p.locationIds.contains('K0_store_49A'));
    s.selectStart(adidas);
    s.selectDestination(coffee);
    final r = s.calculateRoute();
    expect(r, isNotNull);
    expect(r!.floorChangeCount, greaterThanOrEqualTo(1));
    expect(r.floorSequence.first, -1);
    expect(r.floorSequence.last, 0);

    // SVG önbelleğini gerçek bölgede doldur (fake zone'da rootBundle asılı kalır)
    await tester.runAsync(
        () => FloorMapCache.loadAsset('assets/maps/metropol_istanbul/floor_1kat.svg'));

    await tester.pumpWidget(app(s));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Rota Oluştur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rota Oluştur'));
    // Navigasyonda nabız animasyonu sürekli çalışır; pumpAndSettle yerine sabit bekleme.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    // Adım adım navigasyon: ilerleme + talimat kartı görünür
    expect(find.textContaining('. adım'), findsWidgets);
    expect(find.textContaining('kaldı'), findsWidgets);
    expect(find.text('Sonraki adım'), findsWidgets);

    s.dispose();
  });
}
