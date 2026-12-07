import 'package:field_orders/shared/database/catalog_sync_queue_dao.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/database/sql_utils.dart';
import 'package:field_orders/shared/models/catalog_entity.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:sqflite/sqflite.dart';

/// Cache local dos clientes do servidor e dos criados/editados offline.
/// Clientes não têm exclusão na API.
class CustomersDao extends CatalogEntityDao {
  const CustomersDao(this._db) : super(_db, CatalogEntity.customer);

  final Database _db;

  /// Clientes mais novos primeiro, como a API devolve (a página N do cache
  /// corresponde à página N baixada); uuid desempata datas iguais.
  /// [search] filtra pela razão social; [isUnsyncedOnly] mostra só pendentes,
  /// com erro ou em conflito.
  Future<List<Map<String, Object?>>> fetchPage({
    required int limit,
    required int offset,
    String? search,
    bool isUnsyncedOnly = false,
  }) {
    final term = search?.trim() ?? '';
    final where = [
      if (term.isNotEmpty)
        '${CustomersTable.customerName} LIKE ? ${SqlUtils.likeEscape}',
      if (isUnsyncedOnly) '${CustomersTable.syncStatus} != ?',
    ];
    return _db.query(
      CustomersTable.name,
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: [
        if (term.isNotEmpty) SqlUtils.containsPattern(term),
        if (isUnsyncedOnly) SyncStatus.synced.name,
      ],
      orderBy: '${CustomersTable.createdAt} DESC, ${CustomersTable.uuid}',
      limit: limit,
      offset: offset,
    );
  }

  /// Linha do cliente, ou null se não está no cache.
  Future<Map<String, Object?>?> findByUuid(String uuid) =>
      _findBy(CustomersTable.uuid, uuid);

  /// Linha do cliente com este CNPJ, ou null.
  Future<Map<String, Object?>?> findByDocument(String document) =>
      _findBy(CustomersTable.document, document);

  /// Se outro cliente (uuid diferente de [exceptUuid]) tem este CNPJ;
  /// [digits] só com números, comparado sem a máscara gravada.
  Future<bool> hasDocument(String digits, {required String exceptUuid}) async {
    final rows = await _db.query(
      CustomersTable.name,
      columns: [CustomersTable.uuid],
      where:
          "REPLACE(REPLACE(REPLACE(${CustomersTable.document}, '.', ''), "
          "'/', ''), '-', '') = ? AND ${CustomersTable.uuid} <> ?",
      whereArgs: [digits, exceptUuid],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<Map<String, Object?>?> _findBy(String column, String value) async {
    final rows = await _db.query(
      CustomersTable.name,
      where: '$column = ?',
      whereArgs: [value],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }
}
