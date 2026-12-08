/// Regresyon: v1 veritabanı (entrances tablosu yok) üzerine v2 kurulumu.
/// Sürüm 1.2.0'dan 1.2.1'e yükselten kullanıcıda içe aktarma çakışmamalı.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:indoornav/core/database/database_service.dart';
import 'package:indoornav/core/database/dataset_bundle.dart';
import 'package:indoornav/core/database/import_service.dart';
import 'package:indoornav/core/database/schema.dart';
import 'package:indoornav/core/database/navigation_repository.dart';

import '../helpers/test_dataset.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await databaseFactory.setDatabasesPath(
      Directory.systemTemp.createTempSync('indoornav_upgrade_').path,
    );
  });

  test('v1 → v2: mevcut veri korunur, giriş tablosu doldurulur', () async {
    final bundle = loadRealBundle();
    // 1.2.0 veri seti: giriş/çıkış noktaları henüz yok.
    final v1Bundle = DatasetBundle(
      building: bundle.building,
      floors: bundle.floors,
      places: bundle.places,
      locations: bundle.locations,
      graphNodes: bundle.graphNodes,
      graphEdges: bundle.graphEdges,
      entrances: const [],
      metadata: bundle.metadata,
    );
    final dir = await databaseFactory.getDatabasesPath();
    final dbPath = p.join(dir, DatabaseService.dbName);
    if (await databaseFactory.databaseExists(dbPath)) {
      await databaseFactory.deleteDatabase(dbPath);
    }

    // 1) v1 veritabanını kur: tüm tablolar (entrances hariç) + veri.
    final v1 = await databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          for (final stmt in schemaStatements) {
            if (stmt.trim() == entrancesTable.trim()) continue;
            await db.execute(stmt);
          }
          // v1 bu tabloyu bilmiyordu: giriş verisi olmadan içe aktar.
          await ImportService.importAll(db, v1Bundle);
        },
      ),
    );
    expect(
      Sqflite.firstIntValue(await v1.rawQuery('SELECT COUNT(*) FROM nodes')),
      greaterThan(0),
    );
    await v1.close();

    // 2) Uygulama v2 ile açılır: upgrade + içe aktarma hatasız olmalı.
    final svc = DatabaseService();
    final db = await svc.database;
    expect(await db.getVersion(), 2);

    final imported = await svc.ensureImported(bundle);
    expect(imported, isTrue, reason: 'giriş tablosu boştu, veri tazelenmeli');

    final entrances = await NavigationRepository(db).loadEntrances();
    expect(entrances.length, 8);
    expect(
      Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM nodes')),
      greaterThan(0),
    );
    await svc.close();
  });
}
