/// Görsel doğrulama koşum takımı: gerçek uygulamayı 390×844 mantıksal pikselde
/// render eder ve PNG olarak `docs/screenshots/` altına yazar.
///
/// Bu test normal `flutter test` koşusuna dahil DEĞİLDİR (yavaştır ve dosya
/// yazar). Elle çalıştırma:
///
///   flutter test test/screenshots/render_screens_test.dart
///
/// Amaç: arayüz/harita değişikliklerini gözle denetlenebilir kanıtla belgelemek.
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:indoornav/app_state.dart';
import 'package:indoornav/features/map/map_screen.dart' show FloorMapCache;
import 'package:indoornav/features/map/floor_map_overlay.dart';
import 'package:indoornav/features/map/location_shapes.dart';
import 'package:indoornav/features/navigation/navigation_screen.dart';
import 'package:indoornav/features/search/search_screen.dart';
import 'package:indoornav/features/home/endpoint_picker.dart';
import 'package:indoornav/features/shell/app_shell.dart';
import 'package:indoornav/shared/theme/app_theme.dart';

const _outDir = 'docs/screenshots';
const _width = 390.0;
const _height = 844.0;

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> paths) async {
    final loader = FontLoader(family);
    var any = false;
    for (final path in paths) {
      final f = File(path);
      if (!f.existsSync()) continue;
      final bytes = f.readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
      any = true;
    }
    if (any) await loader.load();
  }

  // Metin: sistem sans-serif ailesine Roboto takma adı.
  await load('Roboto', [
    '/System/Library/Fonts/SFNS.ttf',
    '/System/Library/Fonts/HelveticaNeue.ttc',
  ]);
  // Material ikonları (SDK'dan).
  await load('MaterialIcons', [
    '/Users/mehmetefeaytas/development/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]);
}

Future<void> _capture(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot')));
  // toImage/toByteData gerçek async I/O kullanır; fake-async bölgesinde
  // doğrudan await etmek teardown'ı kilitler.
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory(_outDir)..createSync(recursive: true);
    final file = File(p.join(dir.path, '$name.png'));
    file.writeAsBytesSync(data!.buffer.asUint8List());
    // ignore: avoid_print
    print('[screenshot] ${file.path} (${(file.lengthSync() / 1024).toStringAsFixed(0)} KB)');
    image.dispose();
  });
}

Widget _app(AppState state, Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      // Test ortamında sistem fontu yok; yüklenen fontu kullan.
      theme: AppTheme.light(fontFamily: 'Roboto'),
      home: RepaintBoundary(key: const Key('shot'), child: child),
    );

/// Gömülü görseller fake-async'te çözümlenemez; önceden yükle.
Future<void> _precacheImages(WidgetTester tester) async {
  await tester.runAsync(() async {
    const providers = [
      AssetImage('assets/branding/app_mark_152.png'),
    ];
    for (final provider in providers) {
      final stream = provider.resolve(ImageConfiguration.empty);
      final completer = Completer<void>();
      late ImageStreamListener listener;
      listener = ImageStreamListener(
        (_, _) {
          stream.removeListener(listener);
          if (!completer.isCompleted) completer.complete();
        },
        onError: (_, _) {
          stream.removeListener(listener);
          if (!completer.isCompleted) completer.complete();
        },
      );
      stream.addListener(listener);
      await completer.future;
    }
    // Marka logosu + tüm mağaza logoları (liste ekranları hepsini gösterebilir).
    // DİKKAT: `Image.asset(cacheWidth: X)` çağrısı provider'ı `ResizeImage` ile
    // sarar; önbelleği düz `AssetImage` ile ısıtmak işe yaramaz ve logolar
    // ekran görüntüsünde boş kutu olarak çıkar (gerçek cihazda sorun yok).
    const logoCacheWidth = 138; // PlaceLogo(size: 46) → 46*3
    final logos = Directory('assets/logos').listSync().whereType<File>().take(220);
    for (final f in logos) {
      final provider = ResizeImage(
        AssetImage('assets/logos/${p.basename(f.path)}'),
        width: logoCacheWidth,
      );
      final stream = provider.resolve(ImageConfiguration.empty);
      final completer = Completer<void>();
      late ImageStreamListener listener;
      listener = ImageStreamListener(
        (_, _) {
          stream.removeListener(listener);
          if (!completer.isCompleted) completer.complete();
        },
        onError: (_, _) {
          stream.removeListener(listener);
          if (!completer.isCompleted) completer.complete();
        },
      );
      stream.addListener(listener);
      await completer.future;
    }
  });
}

/// Kat planı SVG'leri ve poligonlar fake-async'te çözümlenemez; önceden yükle.
Future<void> _preloadAssets(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final f in ['floor_p1.svg', 'floor_zemin.svg', 'floor_1kat.svg', 'floor_2kat.svg']) {
      await FloorMapCache.loadAsset('assets/maps/metropol_istanbul/$f');
    }
    await LocationShapes.load();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // iCloud senkronlu proje klasöründe SQLite "disk I/O error" verebiliyor;
    // testler veritabanını sistem geçici dizininde tutar (deterministik).
    await databaseFactory.setDatabasesPath(
      Directory.systemTemp.createTempSync('indoornav_shot_').path,
    );
    await _loadFonts();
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

  testWidgets('ana ekran (Keşfet) ekran görüntüsü', (tester) async {
    await _preloadAssets(tester);
    await _precacheImages(tester);
    tester.view.physicalSize = const Size(_width * 2, _height * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);

    final state = (await tester.runAsync(freshState))!;
    await tester.pumpWidget(_app(state, IndoornavShell(state: state)));
    await tester.pump(const Duration(milliseconds: 400));
    await _capture(tester, '01_home');
  });

  testWidgets('harita 2B/3B ekran görüntüsü', (tester) async {
    await _preloadAssets(tester);
    await _precacheImages(tester);
    tester.view.physicalSize = const Size(_width * 2, _height * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);

    final state = (await tester.runAsync(freshState))!;
    await tester.pumpWidget(_app(state, IndoornavShell(state: state)));
    await tester.pump(const Duration(milliseconds: 300));
    // Harita sekmesi
    await tester.tap(find.text('Harita'));
    await tester.pump(const Duration(milliseconds: 600));
    await _capture(tester, '02_map_2d');

    // Giriş/çıkış rozetleri overlay'e ulaşıyor mu? (harita → view → painter)
    var overlayEntrances = -1;
    for (final cp in tester.widgetList<CustomPaint>(find.byType(CustomPaint))) {
      final painter = cp.painter;
      if (painter is FloorMapOverlayPainter) {
        overlayEntrances = painter.entranceNodes.length;
      }
    }
    expect(overlayEntrances, state.entrances.length,
        reason: 'giriş/çıkış düğümleri harita katmanına aktarılmalı');

    // 3B düğmesi
    final btn = find.byIcon(Icons.layers_outlined);
    if (btn.evaluate().isNotEmpty) {
      await tester.tap(btn.last);
      await tester.pump(const Duration(milliseconds: 500));
      await _capture(tester, '03_map_3d');
    }
  });

  testWidgets('arama sonuçları ekran görüntüsü', (tester) async {
    await _preloadAssets(tester);
    await _precacheImages(tester);
    tester.view.physicalSize = const Size(_width * 2, _height * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);

    final state = (await tester.runAsync(freshState))!;
    await tester.pumpWidget(_app(state, SearchScreen(state: state)));
    await tester.pump(const Duration(milliseconds: 400));
    await _capture(tester, '04_search');
  });

  testWidgets('adım adım navigasyon ekran görüntüsü', (tester) async {
    await _preloadAssets(tester);
    await _precacheImages(tester);
    tester.view.physicalSize = const Size(_width * 2, _height * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);

    final state = (await tester.runAsync(freshState))!;
    await tester.runAsync(() async {
      final adidas = state.places.firstWhere((p) => p.locationIds.contains('KE1_store_35'));
      final coffee = state.places.firstWhere((p) => p.locationIds.contains('K0_store_49A'));
      state.selectStart(adidas);
      state.selectDestination(coffee);
      state.calculateRoute();
    });

    await tester.pumpWidget(_app(state, NavigationScreen(state: state)));
    await tester.pump(const Duration(milliseconds: 700));
    await _capture(tester, '05_nav_step1');

    // Sonraki adım
    final next = find.text('Sonraki adım');
    if (next.evaluate().isNotEmpty) {
      await tester.tap(next.first);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text('Sonraki adım').first);
      await tester.pump(const Duration(milliseconds: 600));
      await _capture(tester, '06_nav_step3');
    }
    state.dispose();
  });

  testWidgets('giriş/çıkış seçimi ve girişten rota ekran görüntüleri', (tester) async {
    await _preloadAssets(tester);
    await _precacheImages(tester);
    tester.view.physicalSize = const Size(_width * 2, _height * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);

    final state = (await tester.runAsync(freshState))!;
    await tester.pumpWidget(_app(state, IndoornavShell(state: state)));
    await tester.pump(const Duration(milliseconds: 400));

    // Ana ekrandaki "Giriş / Çıkış" şeridi görünür olacak kadar kaydır.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -430));
    await tester.pump(const Duration(milliseconds: 400));
    await _capture(tester, '07_entrance_picker');


    // Girişten mağazaya rota: rota motoru uç noktayı doğrudan kullanır.
    await tester.runAsync(() async {
      final entrance = state.entrances.firstWhere((e) => e.floorNo == -2);
      final target = state.places.firstWhere((p) => p.locationIds.contains('KE2_store_56'));
      state.selectStartEntrance(entrance);
      state.selectDestination(target);
      state.calculateRoute();
    });
    await tester.pumpWidget(_app(state, NavigationScreen(state: state)));
    await tester.pump(const Duration(milliseconds: 700));
    await _capture(tester, '08_entrance_route');
    state.dispose();
  });

  testWidgets('giriş noktası seçim sayfası', (tester) async {
    await _preloadAssets(tester);
    await _precacheImages(tester);
    tester.view.physicalSize = const Size(_width * 2, _height * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);

    final state = (await tester.runAsync(freshState))!;
    // Uç nokta seçiciyi doğrudan aç (ana ekran kaydırmasına bağlı değil).
    // Alt sayfa kök Navigator'a çıkar; yakalamak için RepaintBoundary
    // MaterialApp'in builder'ında, yani tüm katmanların üstünde olmalı.
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(fontFamily: 'Roboto'),
      builder: (context, child) => RepaintBoundary(key: const Key('shot'), child: child!),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () => showEndpointPicker(
                context,
                state,
                asStart: true,
                onSearch: () {},
              ),
              child: const Text('Başlangıç seç'),
            ),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Başlangıç seç'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await _capture(tester, '09_entrance_picker_sheet');
    state.dispose();
  });
}
