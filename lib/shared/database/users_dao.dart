import 'package:field_orders/shared/database/database_tables.dart';
import 'package:sqflite/sqflite.dart';

/// Cache local dos usuários do candidato; só leitura, sem edição offline.
class UsersDao {
  const UsersDao(this._db);

  final Database _db;

  /// Grava ou substitui as linhas do servidor (refresh, paginação).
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

  /// Usuários mais novos primeiro, como a API devolve (a página N do cache
  /// corresponde à página N baixada); uuid desempata datas iguais.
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
