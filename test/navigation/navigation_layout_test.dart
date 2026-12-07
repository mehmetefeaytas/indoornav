/// Navigasyon/harita yerleşim regresyon testleri.
///
/// Bu testler, kullanıcı testinde yakalanan üç somut kusuru kilitler:
/// 1. 3B'de rota çizgisinin devleşmesi (yanlış ölçek hesabı),
/// 2. navigasyonda haritanın "ince şerit" kalması (odak uygulanmaması),
/// 3. ilk talimatın yön tarif etmeyen "Başlangıç: …" olması.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:indoornav/app_state.dart';
import 'package:indoornav/features/map/floor_map_painter.dart';
import 'package:indoornav/features/map/location_shapes.dart';
import 'package:indoornav/features/map/map_screen.dart' show FloorMapCache;
import 'package:indoornav/features/map/svg_map_data.dart';
import 'package:indoornav/features/navigation/navigation_screen.dart';
import 'package:indoornav/shared/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('matrixScale 2B/3B gerçek ölçeği verir (getMaxScaleOnAxis yanıltıcı)', () {
    // 2B: saf ölçek matrisi. getMaxScaleOnAxis() z ekseni 1 kaldığı için
    // 1.0 döner; matrixScale doğru değeri vermelidir.
    final flat = Matrix4.identity()..scaleByDouble(0.1157, 0.1157, 1, 1);
    expect(flat.getMaxScaleOnAxis(), 1.0);
    expect(FloorMapPainter.matrixScale(flat), closeTo(0.1157, 0.0001));

    // 3B: eğimli matris 2B'den belirgin biçimde büyük olmalı.
    final data = SvgMapData(const [], 3500, 1500);
    final m2d = FloorMapPainter.matrixFor(const Size(390, 420), data);
    final m3d = FloorMapPainter.matrixFor(const Size(390, 420), data, tilt: 0.34);
    expect(FloorMapPainter.matrixScale(m3d),
        greaterThan(FloorMapPainter.matrixScale(m2d) * 1.5));
  });

  testWidgets('navigasyon: harita yakınlaşır, ilk adım yön tarif eder', (tester) async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await databaseFactory.setDatabasesPath(
      Directory.systemTemp.createTempSync('indoornav_nav_').path,
    );

    await tester.runAsync(() async {
      for (final f in ['floor_p1.svg', 'floor_zemin.svg', 'floor_1kat.svg', 'floor_2kat.svg']) {
        await FloorMapCache.loadAsset('assets/maps/metropol_istanbul/$f');
      }
      await LocationShapes.load();
    });
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);

    final state = (await tester.runAsync(() async {
      final s = AppState();
      await s.initialize();
      final adidas = s.places.firstWhere((pl) => pl.locationIds.contains('KE1_store_35'));
      final coffee = s.places.firstWhere((pl) => pl.locationIds.contains('K0_store_49A'));
      s.selectStart(adidas);
      s.selectDestination(coffee);
      s.calculateRoute();
      return s;
    }))!;

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(fontFamily: 'Roboto'),
      home: NavigationScreen(state: state),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }

    final painters = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((c) => c.painter)
        .whereType<FloorMapPainter>()
        .toList();
    expect(painters, isNotEmpty, reason: 'kat planı çizilmeli');
    // Odak uygulanmamış olsa zoom 1.0 kalır ve plan ince bir şerit olur.
    expect(painters.first.zoom, greaterThan(2.0));

    // İlk talimat "Başlangıç: …" bilgi satırı değil, gerçek bir yön olmalı.
    expect(find.textContaining('Başlangıç:').evaluate().isEmpty, isTrue);
    expect(find.textContaining('ilerleyin').evaluate().isNotEmpty, isTrue);

    state.dispose();
  });

  testWidgets('navigasyon küçük ekranda (iPhone SE) taşmaz', (tester) async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await databaseFactory.setDatabasesPath(
      Directory.systemTemp.createTempSync('indoornav_nav_small_').path,
    );
    await tester.runAsync(() async {
      for (final f in ['floor_p1.svg', 'floor_zemin.svg', 'floor_1kat.svg', 'floor_2kat.svg']) {
        await FloorMapCache.loadAsset('assets/maps/metropol_istanbul/$f');
      }
      await LocationShapes.load();
    });
    tester.view.physicalSize = const Size(375 * 2, 667 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);

    final state = (await tester.runAsync(() async {
      final s = AppState();
      await s.initialize();
      final adidas = s.places.firstWhere((pl) => pl.locationIds.contains('KE1_store_35'));
      final coffee = s.places.firstWhere((pl) => pl.locationIds.contains('K0_store_49A'));
      s.selectStart(adidas);
      s.selectDestination(coffee);
      s.calculateRoute();
      return s;
    }))!;

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(fontFamily: 'Roboto'),
      home: NavigationScreen(state: state),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }

    // Taşma hatası varsa test zaten kırmızıya döner; ek olarak temel
    // kontrollerin görünür olduğunu doğrula.
    expect(find.text('Sonraki adım'), findsOneWidget);
    expect(find.byTooltip('Kapat'), findsOneWidget);
    expect(tester.takeException(), isNull);
    state.dispose();
  });
}
