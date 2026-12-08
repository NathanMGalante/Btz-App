import 'dart:convert';

import 'package:field_orders/shared/database/catalog_sync_queue_dao.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/database/sync_queue_dao.dart';
import 'package:field_orders/shared/models/sync_operation.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:sqflite/sqflite.dart';

class OrdersDao {
  OrdersDao(this._db);

  static const String _byLocalId = '${OrdersTable.localId} = ?';

  static const String _byOwnerAndLocalId =
      '${OrdersTable.ownerUserUuid} = ? AND ${OrdersTable.localId} = ?';
  static const String _withoutQueue =
      'NOT EXISTS (SELECT 1 FROM ${SyncQueueTable.name} q WHERE '
      'q.${SyncQueueTable.orderLocalId} = '
      '${OrdersTable.name}.${OrdersTable.localId})';

  static const List<String> _columnsWithDeletion = [
    '*',
    'EXISTS (SELECT 1 FROM ${SyncQueueTable.name} d WHERE '
        'd.${SyncQueueTable.orderLocalId} = '
        '${OrdersTable.name}.${OrdersTable.localId} AND '
        'd.${SyncQueueTable.operation} = ?) AS ${OrdersTable.pendingDeletion}',
  ];

  final Database _db;

  final _deletedServerUuids = <String>{};

  final _sendingCreates = <int>{};

  void markSendingCreate(int localId) => _sendingCreates.add(localId);

  void unmarkSendingCreate(int localId) => _sendingCreates.remove(localId);

  Future<List<Map<String, Object?>>> fetchPage({
    required String ownerUserUuid,
    required int limit,
    required int offset,
    String? status,
    List<String> syncStatuses = const [],
    String? customerUuid,
  }) => _db.query(
    OrdersTable.name,
    columns: _columnsWithDeletion,
    where: [
      '${OrdersTable.ownerUserUuid} = ?',
      if (status != null) '${OrdersTable.status} = ?',
      if (syncStatuses.isNotEmpty)
        '${OrdersTable.syncStatus} IN '
            '(${List.filled(syncStatuses.length, '?').join(', ')})',
      if (customerUuid != null) '${OrdersTable.customerUuid} = ?',
      '(${OrdersTable.syncStatus} = ? OR NOT EXISTS (SELECT 1 FROM '
          '${SyncQueueTable.name} q WHERE q.${SyncQueueTable.orderLocalId} = '
          '${OrdersTable.name}.${OrdersTable.localId} AND '
          'q.${SyncQueueTable.operation} = ?))',
    ].join(' AND '),
    whereArgs: [
      SyncOperation.delete.name,
      ownerUserUuid,
      ?status,
      ...syncStatuses,
      ?customerUuid,
      SyncStatus.conflict.name,
      SyncOperation.delete.name,
    ],
    orderBy: '${OrdersTable.createdAt} DESC, ${OrdersTable.localId} DESC',
    limit: limit,
    offset: offset,
  );

  Future<Map<String, Object?>?> findByLocalId(
    int localId, {
    required String ownerUserUuid,
  }) async {
    final rows = await _db.query(
      OrdersTable.name,
      columns: _columnsWithDeletion,
      where: _byOwnerAndLocalId,
      whereArgs: [SyncOperation.delete.name, ownerUserUuid, localId],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<List<Map<String, Object?>>> fetchItems(int orderLocalId) => _db.query(
    OrderItemsTable.name,
    where: '${OrderItemsTable.orderLocalId} = ?',
    whereArgs: [orderLocalId],
    orderBy: OrderItemsTable.position,
  );

  Future<int> saveLocal({
    required String ownerUserUuid,
    required Map<String, Object?> order,
    List<Map<String, Object?>>? items,
    required SyncOperation operation,
    required Map<String, Object?> payload,
    bool shouldReplaceQueued = false,
    bool shouldEnqueueSend = false,
  }) => _db.transaction((txn) async {
    final values = {
      ...order,
      OrdersTable.ownerUserUuid: ownerUserUuid,
      OrdersTable.syncStatus: SyncStatus.pending.name,
      if (shouldReplaceQueued) ...{
        OrdersTable.serverSnapshot: null,
        OrdersTable.conflictReason: null,
      },
    };
    var localId = order[OrdersTable.localId] as int?;
    if (localId == null) {
      localId = await txn.insert(OrdersTable.name, values);
    } else {
      final changed = await txn.update(
        OrdersTable.name,
        values,
        where: _byOwnerAndLocalId,
        whereArgs: [ownerUserUuid, localId],
      );
      if (changed == 0) throw StateError('Pedido $localId não encontrado');
    }
    if (items != null) await _replaceItems(txn, localId, items);
    final queue = SyncQueueDao(txn);
    if (shouldReplaceQueued) await queue.removeByOrder(localId);
    final mergedIntoCreate =
        operation == SyncOperation.update &&
        await queue.replaceCreatePayload(localId, payload);
    if (!mergedIntoCreate) {
      await queue.enqueue(
        ownerUserUuid: ownerUserUuid,
        orderLocalId: localId,
        operation: operation,
        payload: payload,
      );
    }
    if (shouldEnqueueSend) {
      await queue.enqueue(
        ownerUserUuid: ownerUserUuid,
        orderLocalId: localId,
        operation: SyncOperation.status,
        payload: const {'status': 'sent'},
      );
    }
    return localId;
  });

  Future<bool> upsertFromServer({
    required String ownerUserUuid,
    required Map<String, Object?> order,
    List<Map<String, Object?>>? items,
  }) => _db.transaction((txn) async {
    final rows = await txn.query(
      OrdersTable.name,
      columns: [OrdersTable.localId, OrdersTable.syncStatus],
      where:
          '${OrdersTable.ownerUserUuid} = ? AND ${OrdersTable.serverUuid} = ?',
      whereArgs: [ownerUserUuid, order[OrdersTable.serverUuid]! as String],
      limit: 1,
    );
    final values = {
      ...order,
      OrdersTable.ownerUserUuid: ownerUserUuid,
      OrdersTable.syncStatus: SyncStatus.synced.name,
    };
    final int localId;
    if (rows.isEmpty) {
      if (_deletedServerUuids.contains(order[OrdersTable.serverUuid])) {
        return false;
      }
      localId = await txn.insert(OrdersTable.name, values);
    } else {
      if (rows.first[OrdersTable.syncStatus] != SyncStatus.synced.name) {
        return false;
      }
      localId = rows.first[OrdersTable.localId]! as int;
      await txn.update(
        OrdersTable.name,
        values,
        where: _byLocalId,
        whereArgs: [localId],
      );
    }
    if (items != null) await _replaceItems(txn, localId, items);
    return true;
  });

  Future<void> confirmSync({
    required int queueId,
    required int localId,
    required Map<String, Object?> sentPayload,
    required Map<String, Object?> serverValues,
  }) => _db.transaction((txn) async {
    final queue = SyncQueueDao(txn);
    if (!await queue.turnIntoUpdateIfEdited(queueId, sentPayload)) {
      await queue.remove(queueId);
    }
    final serverUuid = serverValues[OrdersTable.serverUuid];
    if (serverUuid != null) {
      await txn.delete(
        OrdersTable.name,
        where:
            '${OrdersTable.serverUuid} = ? AND ${OrdersTable.localId} <> ? '
            'AND ${OrdersTable.ownerUserUuid} = (SELECT '
            '${OrdersTable.ownerUserUuid} FROM ${OrdersTable.name} '
            'WHERE ${OrdersTable.localId} = ?)',
        whereArgs: [serverUuid, localId, localId],
      );
    }
    final hasPending = await queue.countByOrder(localId) > 0;
    final values = hasPending
        ? {
            for (final column in [OrdersTable.serverUuid, OrdersTable.version])
              if (serverValues.containsKey(column))
                column: serverValues[column],
          }
        : {...serverValues, OrdersTable.syncStatus: SyncStatus.synced.name};
    if (values.isEmpty) return;
    await txn.update(
      OrdersTable.name,
      values,
      where: _byLocalId,
      whereArgs: [localId],
    );
  });

  Future<void> markConflict(
    int localId,
    Map<String, Object?>? serverSnapshot, {
    required String ownerUserUuid,
    String? reason,
  }) => _db.update(
    OrdersTable.name,
    {
      OrdersTable.syncStatus: SyncStatus.conflict.name,
      OrdersTable.serverSnapshot: serverSnapshot == null
          ? null
          : jsonEncode(serverSnapshot),
      OrdersTable.conflictReason: reason,
    },
    where: _byOwnerAndLocalId,
    whereArgs: [ownerUserUuid, localId],
  );

  Future<void> resolveConflictKeepLocal(
    int localId, {
    required String ownerUserUuid,
    int? serverVersion,
  }) => _db.update(
    OrdersTable.name,
    {
      OrdersTable.version: ?serverVersion,
      OrdersTable.syncStatus: SyncStatus.pending.name,
      OrdersTable.serverSnapshot: null,
      OrdersTable.conflictReason: null,
    },
    where: _byOwnerAndLocalId,
    whereArgs: [ownerUserUuid, localId],
  );

  Future<void> resolveConflictUseServer(
    int localId, {
    required String ownerUserUuid,
    required Map<String, Object?> serverOrder,
    required List<Map<String, Object?>> items,
  }) => _db.transaction((txn) async {
    final changed = await txn.update(
      OrdersTable.name,
      {
        ...serverOrder,
        OrdersTable.syncStatus: SyncStatus.synced.name,
        OrdersTable.serverSnapshot: null,
        OrdersTable.conflictReason: null,
      },
      where: _byOwnerAndLocalId,
      whereArgs: [ownerUserUuid, localId],
    );
    if (changed == 0) return;
    await _replaceItems(txn, localId, items);
    await SyncQueueDao(txn).removeByOrder(localId);
  });

  Future<void> delete(int localId, {required String ownerUserUuid}) =>
      _db.transaction((txn) async {
        final rows = await txn.query(
          OrdersTable.name,
          columns: [OrdersTable.serverUuid],
          where: _byOwnerAndLocalId,
          whereArgs: [ownerUserUuid, localId],
          limit: 1,
        );
        final serverUuid = rows.isEmpty
            ? null
            : rows.first[OrdersTable.serverUuid] as String?;
        if (serverUuid != null) _deletedServerUuids.add(serverUuid);
        await txn.delete(
          OrdersTable.name,
          where: _byOwnerAndLocalId,
          whereArgs: [ownerUserUuid, localId],
        );
      });

  Future<void> deleteUnsent({
    required String ownerUserUuid,
    required int localId,
  }) => _db.transaction((txn) async {
    if (!_sendingCreates.contains(localId)) {
      await txn.delete(
        OrdersTable.name,
        where: _byOwnerAndLocalId,
        whereArgs: [ownerUserUuid, localId],
      );
      return;
    }
    final changed = await txn.update(
      OrdersTable.name,
      {OrdersTable.syncStatus: SyncStatus.pending.name},
      where: _byOwnerAndLocalId,
      whereArgs: [ownerUserUuid, localId],
    );
    if (changed == 0) return;
    await SyncQueueDao(txn).enqueue(
      ownerUserUuid: ownerUserUuid,
      orderLocalId: localId,
      operation: SyncOperation.delete,
      payload: const {},
    );
  });

  Future<List<Map<String, Object?>>> fetchSyncedRefs({
    required String ownerUserUuid,
    String? customerUuid,
  }) => _db.query(
    OrdersTable.name,
    columns: [
      OrdersTable.localId,
      OrdersTable.serverUuid,
      OrdersTable.createdAt,
    ],
    where: [
      '${OrdersTable.ownerUserUuid} = ?',
      if (customerUuid != null) '${OrdersTable.customerUuid} = ?',
      '${OrdersTable.syncStatus} = ?',
      '${OrdersTable.serverUuid} IS NOT NULL',
      _withoutQueue,
    ].join(' AND '),
    whereArgs: [ownerUserUuid, ?customerUuid, SyncStatus.synced.name],
  );

  Future<void> deleteSynced(List<int> localIds) async {
    for (final localId in localIds) {
      await _db.delete(
        OrdersTable.name,
        where:
            '$_byLocalId AND ${OrdersTable.syncStatus} = ? AND $_withoutQueue',
        whereArgs: [localId, SyncStatus.synced.name],
      );
    }
  }

  Future<void> deleteOwnerData(String ownerUserUuid) async {
    await _db.transaction((txn) async {
      await CatalogSyncQueueDao(txn).deleteOwnerData(ownerUserUuid);
      for (final (table, column) in [
        (SyncQueueTable.name, SyncQueueTable.ownerUserUuid),
        (OrdersTable.name, OrdersTable.ownerUserUuid),
        (AppSettingsTable.name, AppSettingsTable.ownerUserUuid),
      ]) {
        await txn.delete(
          table,
          where: '$column = ?',
          whereArgs: [ownerUserUuid],
        );
      }
      await txn.delete(UsersTable.name);
    });
    _deletedServerUuids.clear();
  }

  Future<void> _replaceItems(
    Transaction txn,
    int localId,
    List<Map<String, Object?>> items,
  ) async {
    await txn.delete(
      OrderItemsTable.name,
      where: '${OrderItemsTable.orderLocalId} = ?',
      whereArgs: [localId],
    );
    final batch = txn.batch();
    for (final item in items) {
      batch.insert(OrderItemsTable.name, {
        ...item,
        OrderItemsTable.orderLocalId: localId,
      });
    }
    await batch.commit(noResult: true);
  }
}
