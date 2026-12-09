import 'package:path/path.dart';
import 'package:field_orders/shared/database/migrations/migration_v1.dart';
import 'package:field_orders/shared/database/migrations/migration_v2.dart';
import 'package:field_orders/shared/database/migrations/migration_v3.dart';
import 'package:field_orders/shared/database/migrations/migration_v4.dart';
import 'package:field_orders/shared/database/migrations/migration_v5.dart';
import 'package:sqflite/sqflite.dart';

abstract final class AppDatabase {
  static const String fileName = 'field_orders.db';
  static const List<List<String>> migrations = [
    migrationV1,
    migrationV2,
    migrationV3,
    migrationV4,
    migrationV5,
  ];
  static const int currentVersion = 5;

  static Future<Database> open({DatabaseFactory? factory, String? path}) async {
    final dbFactory = factory ?? databaseFactory;
    final dbPath = path ?? join(await dbFactory.getDatabasesPath(), fileName);
    return dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: currentVersion,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) => migrate(db, 0, version),
        onUpgrade: migrate,
      ),
    );
  }

  static Future<void> migrate(Database db, int from, int to) async {
    final batch = db.batch();
    for (final migration in migrations.sublist(from, to)) {
      migration.forEach(batch.execute);
    }
    await batch.commit(noResult: true);
  }
}
