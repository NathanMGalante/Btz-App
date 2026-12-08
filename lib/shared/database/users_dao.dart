import 'package:field_orders/shared/database/database_tables.dart';
import 'package:sqflite/sqflite.dart';

class UsersDao {
  const UsersDao(this._db);

  final Database _db;

  Future<void> upsertAll(List<Map<String, Object?>> rows) async {
    final batch = _db.batch();
    for (final row in rows) {
      batch.insert(
        UsersTable.name,
        row,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, Object?>>> fetchPage({
    required int limit,
    required int offset,
  }) => _db.query(
    UsersTable.name,
    orderBy: '${UsersTable.createdAt} DESC, ${UsersTable.uuid}',
    limit: limit,
    offset: offset,
  );
}
