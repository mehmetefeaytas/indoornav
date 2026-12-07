/// SQLite testleri (brief §13.7–13.8): içe aktarma, kalıcılık, QR eşleştirme.
/// sqflite_common_ffi ile fiziksel dosya tabanlı veritabanı üzerinde çalışır.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:indoornav/core/constants/app_constants.dart';
import 'package:indoornav/core/database/import_service.dart';
import 'package:indoornav/core/database/navigation_repository.dart';

import '../helpers/test_dataset.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late String dbPath;

  setUp(() async {
    final dir = await getDatabasesPath();
    dbPath = p.join(dir, 'indoornav_test.db');
    if (await databaseFactory.databaseExists(dbPath)) {
      await databaseFactory.deleteDatabase(dbPath);
    }
  });

  Future<Database> openFreshDb() => databaseFactory.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, v) => createTestSchema(db),
        ),
      );

  test('içe aktarma: tüm tablolar dolar, sayılar veri setiyle tutarlı', () async {
    final bundle = loadRealBundle();
    final db = await openFreshDb();
    await ImportService.importAll(db, bundle);

    final nodes = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM nodes'));
    final edges = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM edges'));
    final places = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM places'));
    final floors = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM floors'));
    final qr = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM qr_locations'));
    final meta = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM dataset_metadata'));
    final entrances = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM entrances'));

    expect(nodes, bundle.graphNodes.length);
    expect(edges, bundle.graphEdges.length);
    expect(places, 217); // 205 mağaza + 12 hizmet
    expect(floors, 4);
    expect(qr, greaterThan(200)); // her konum düğümü için QR
    expect(meta, greaterThan(0));
    expect(entrances, bundle.entrances.length);
    expect(entrances, greaterThan(0));

    await db.close();
  });

  test('kalıcılık: veritabanı kapanıp açılınca veri korunur', () async {
    final bundle = loadRealBundle();
    final db1 = await openFreshDb();
    await ImportService.importAll(db1, bundle);
    final countBefore =
        Sqflite.firstIntValue(await db1.rawQuery('SELECT COUNT(*) FROM nodes'));
    await db1.close();

    // yeniden aç (onCreate çağrılmaz — şema ve veri korunur)
    final db2 = await databaseFactory.openDatabase(dbPath);
    final countAfter =
        Sqflite.firstIntValue(await db2.rawQuery('SELECT COUNT(*) FROM nodes'));
    expect(countAfter, countBefore);
    expect(countAfter, 527);
    await db2.close();
  });

  test('repository: graf yükleme + arama + QR eşleştirme', () async {
    final bundle = loadRealBundle();
    final db = await openFreshDb();
    await ImportService.importAll(db, bundle);

    final repo = NavigationRepository(db);
    final graph = await repo.loadGraph();
    expect(graph.nodes.length, 527);

    // arama: internetsiz SQLite sorgusu
    final results = await repo.searchPlaces('adidas');
    expect(results, isNotEmpty);
    expect(results.first.name, contains('Adidas'));

    final all = await repo.searchPlaces('');
    expect(all.length, 217);

    // QR eşleştirme: Adidas konumu
    final adidasLoc = bundle.locations.firstWhere((l) => l.locationId == 'KE1_store_35');
    final code = QrFormat.encode(floorNo: -1, locationId: 'KE1_store_35');
    final node = await repo.nodeByQrCode(code);
    expect(node, isNotNull);
    expect(node!.locationId, 'KE1_store_35');
    expect(node.floorNo, -1);
    expect(adidasLoc.floorNo, -1);

    // geçersiz QR
    expect(await repo.nodeByQrCode('GECERSIZ:QR'), isNull);
    expect(await repo.nodeByQrCode('INDOORNAV:METROPOL:FLOOR_N2:KE2_yok_99'), isNull);

    await db.close();
  });
}
