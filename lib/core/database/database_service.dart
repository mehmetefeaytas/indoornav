/// SQLite servis katmanı: açılış, şema kurulumu, ilk açılışta JSON import.
library;

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'dataset_bundle.dart';
import 'import_service.dart';
import 'schema.dart';

class DatabaseService {
  static const dbName = 'indoornav.db';

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final path = p.join(await getDatabasesPath(), dbName);
    return openDatabase(
      path,
      version: databaseVersion,
      onCreate: (db, version) async {
        for (final stmt in schemaStatements) {
          await db.execute(stmt);
        }
        await db.execute(entrancesIndex);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // v1 → v2: giriş/çıkış tablosu. Veri seti sürümü de değiştiği için
        // import katmanı tabloları tazeleyip `entrances.json`'u yükler.
        if (oldVersion < 2) {
          await db.execute(entrancesTable);
          await db.execute(entrancesIndex);
        }
      },
    );
  }

  /// Uygulama ilk açılışı: veritabanı boşsa veri setini içe aktarır.
  /// Sonraki açılışlarda mevcut veri korunur (brief §7).
  Future<bool> ensureImported(DatasetBundle bundle) async {
    final db = await database;
    final count = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM nodes'),
        ) ??
        0;
    final entranceCount = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM entrances'),
        ) ??
        0;
    // Giriş tablosu boşsa (v1 → v2 geçişi) veri seti yeniden içe aktarılır.
    if (count > 0 && entranceCount > 0) {
      await _refreshMetadataIfChanged(db, bundle);
      return false; // içe aktarma yapılmadı — mevcut veri korundu
    }
    await ImportService.importAll(db, bundle);
    return true; // ilk içe aktarma yapıldı
  }

  Future<void> _refreshMetadataIfChanged(Database db, DatasetBundle bundle) async {
    final bundledGenerated = bundle.metadata['generatedAt'];
    final row = await db.query('dataset_metadata',
        where: 'key = ?', whereArgs: ['generatedAt'], limit: 1);
    final dbGenerated = row.isEmpty ? null : row.first['value'] as String?;
    if (dbGenerated == null || (bundledGenerated != null && bundledGenerated != dbGenerated)) {
      // yeni veri seti sürümü: tabloları tazele (idempotent yeniden import)
      await db.transaction((txn) async {
        for (final t in [
          'entrances',
          'qr_locations',
          'dataset_metadata',
          'map_assets',
          'places',
          'edges',
          'nodes',
          'floors',
          'buildings'
        ]) {
          await txn.delete(t);
        }
      });
      await ImportService.importAll(db, bundle);
    }
  }

  /// Sıfırlama (geliştirme/test amaçlı).
  Future<void> reset() async {
    final db = await database;
    await db.transaction((txn) async {
      for (final t in [
        'entrances',
        'qr_locations',
        'dataset_metadata',
        'map_assets',
        'places',
        'edges',
        'nodes',
        'floors',
        'buildings'
      ]) {
        await txn.delete(t);
      }
    });
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
