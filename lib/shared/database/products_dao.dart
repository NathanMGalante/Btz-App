import 'package:field_orders/shared/database/catalog_sync_queue_dao.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/database/sql_utils.dart';
import 'package:field_orders/shared/models/catalog_entity.dart';
import 'package:field_orders/shared/models/catalog_operation.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:sqflite/sqflite.dart';

class ProductsDao extends CatalogEntityDao {
  const ProductsDao(this._db) : super(_db, CatalogEntity.product);

  final Database _db;

  static const String _byUuid = '${ProductsTable.uuid} = ?';

  Future<List<Map<String, Object?>>> fetchPage({
    required int limit,
    required int offset,
    String? search,
    bool? isActive,
    bool isUnsyncedOnly = false,
  }) {
    final term = search?.trim() ?? '';
    final pattern = SqlUtils.containsPattern(term);
    final where = [
      if (term.isNotEmpty)
        '(${ProductsTable.productName} LIKE ? ${SqlUtils.likeEscape} OR '
            '${ProductsTable.sku} LIKE ? ${SqlUtils.likeEscape})',
      if (isActive != null) '${ProductsTable.active} = ?',
      if (isUnsyncedOnly) '${ProductsTable.syncStatus} != ?',
      '(${ProductsTable.syncStatus} = ? OR NOT EXISTS (SELECT 1 FROM '
          '${CatalogSyncQueueTable.name} q WHERE '
          'q.${CatalogSyncQueueTable.entityUuid} = '
          '${ProductsTable.name}.${ProductsTable.uuid} AND '
          'q.${CatalogSyncQueueTable.operation} = ?))',
    ];
    return _db.query(
      ProductsTable.name,
      where: where.join(' AND '),
      whereArgs: [
        if (term.isNotEmpty) ...[pattern, pattern],
        if (isActive != null) isActive ? 1 : 0,
        if (isUnsyncedOnly) SyncStatus.synced.name,
        SyncStatus.conflict.name,
        CatalogOperation.delete.name,
      ],
      orderBy:
          '${ProductsTable.productName} COLLATE NOCASE, ${ProductsTable.uuid}',
      limit: limit,
      offset: offset,
    );
  }

  static const _maxUuidsPerQuery = 500;

  Future<List<Map<String, Object?>>> fetchByUuids(Set<String> uuids) async {
    final list = uuids.toList();
    final rows = <Map<String, Object?>>[];
    for (var start = 0; start < list.length; start += _maxUuidsPerQuery) {
      final chunk = list.skip(start).take(_maxUuidsPerQuery).toList();
      final placeholders = List.filled(chunk.length, '?').join(', ');
      rows.addAll(
        await _db.query(
          ProductsTable.name,
          where: '${ProductsTable.uuid} IN ($placeholders)',
          whereArgs: chunk,
        ),
      );
    }
    return rows;
  }

  Future<Map<String, Object?>?> findBySku(String sku) async {
    final rows = await _db.query(
      ProductsTable.name,
      where: '${ProductsTable.sku} = ?',
      whereArgs: [sku],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<bool> hasSku(String sku, {required String exceptUuid}) async {
    final rows = await _db.query(
      ProductsTable.name,
      columns: [ProductsTable.uuid],
      where: '${ProductsTable.sku} = ? AND ${ProductsTable.uuid} <> ?',
      whereArgs: [sku, exceptUuid],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> deleteLocal({
    required String ownerUserUuid,
    required String uuid,
  }) => _db.transaction((txn) async {
    final queue = CatalogSyncQueueDao(txn);
    if (await queue.has(uuid, operation: CatalogOperation.create)) {
      await txn.delete(ProductsTable.name, where: _byUuid, whereArgs: [uuid]);
      await queue.removeByEntity(uuid);
      return;
    }
    final changed = await txn.update(
      ProductsTable.name,
      {
        ProductsTable.syncStatus: SyncStatus.pending.name,
        ProductsTable.serverSnapshot: null,
        ProductsTable.conflictReason: null,
      },
      where: _byUuid,
      whereArgs: [uuid],
    );
    if (changed == 0) return;
    await queue.removeByEntity(uuid);
    await queue.enqueue(
      ownerUserUuid: ownerUserUuid,
      entity: CatalogEntity.product,
      entityUuid: uuid,
      operation: CatalogOperation.delete,
      payload: const {},
    );
  });

  Future<void> confirmDelete({required int queueId, required String uuid}) =>
      _db.transaction((txn) async {
        await CatalogSyncQueueDao(txn).remove(queueId);
        await txn.delete(ProductsTable.name, where: _byUuid, whereArgs: [uuid]);
      });
}
