import 'dart:convert';

import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/models/sync_operation.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:sqflite/sqflite.dart';

class SyncQueueDao {
  const SyncQueueDao(this._db);

  final DatabaseExecutor _db;

  Future<int> enqueue({
    required String ownerUserUuid,
    required int orderLocalId,
    required SyncOperation operation,
    required Map<String, Object?> payload,
  }) => _db.insert(SyncQueueTable.name, {
    SyncQueueTable.ownerUserUuid: ownerUserUuid,
    SyncQueueTable.orderLocalId: orderLocalId,
    SyncQueueTable.operation: operation.name,
    SyncQueueTable.payload: jsonEncode(payload),
    SyncQueueTable.createdAt: DateTime.now().toUtc().toIso8601String(),
  });

  Future<Map<String, Object?>?> peek(
    String ownerUserUuid, {
    Set<int> skipOrders = const {},
  }) async {
    final skipPlaceholders = List.filled(skipOrders.length, '?').join(', ');
    final rows = await _db.rawQuery(
      'SELECT q.* FROM ${SyncQueueTable.name} q '
      'JOIN ${OrdersTable.name} o '
      'ON o.${OrdersTable.localId} = q.${SyncQueueTable.orderLocalId} '
      'WHERE q.${SyncQueueTable.ownerUserUuid} = ? '
      'AND o.${OrdersTable.syncStatus} <> ? '
      '${skipOrders.isEmpty ? '' : 'AND q.${SyncQueueTable.orderLocalId} NOT IN ($skipPlaceholders) '}'
      'ORDER BY q.${SyncQueueTable.id} LIMIT 1',
      [ownerUserUuid, SyncStatus.conflict.name, ...skipOrders],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return {
      ...row,
      SyncQueueTable.payload: jsonDecode(
        row[SyncQueueTable.payload]! as String,
      ),
    };
  }

  Future<int> countByOrder(int orderLocalId) async {
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS total FROM ${SyncQueueTable.name} '
      'WHERE ${SyncQueueTable.orderLocalId} = ?',
      [orderLocalId],
    );
    return rows.first['total']! as int;
  }

  Future<int> countPendingOrders(
    String ownerUserUuid, {
    SyncStatus? status,
  }) async {
    final rows = await _db.rawQuery(
      'SELECT COUNT(DISTINCT q.${SyncQueueTable.orderLocalId}) AS total '
      'FROM ${SyncQueueTable.name} q '
      'LEFT JOIN ${OrdersTable.name} o '
      'ON o.${OrdersTable.localId} = q.${SyncQueueTable.orderLocalId} '
      'WHERE q.${SyncQueueTable.ownerUserUuid} = ? '
      '${status == null ? '' : 'AND o.${OrdersTable.syncStatus} = ? '}',
      [ownerUserUuid, ?status?.name],
    );
    return rows.first['total']! as int;
  }

  Future<bool> replaceCreatePayload(
    int orderLocalId,
    Map<String, Object?> payload,
  ) async {
    final changed = await _db.update(
      SyncQueueTable.name,
      {SyncQueueTable.payload: jsonEncode(payload)},
      where:
          '${SyncQueueTable.orderLocalId} = ? AND ${SyncQueueTable.operation} = ?',
      whereArgs: [orderLocalId, SyncOperation.create.name],
    );
    return changed > 0;
  }

  Future<bool> turnIntoUpdateIfEdited(
    int id,
    Map<String, Object?> sentPayload,
  ) async {
    final changed = await _db.update(
      SyncQueueTable.name,
      {SyncQueueTable.operation: SyncOperation.update.name},
      where: '${SyncQueueTable.id} = ? AND ${SyncQueueTable.payload} <> ?',
      whereArgs: [id, jsonEncode(sentPayload)],
    );
    return changed > 0;
  }

  Future<void> remove(int id) => _db.delete(
    SyncQueueTable.name,
    where: '${SyncQueueTable.id} = ?',
    whereArgs: [id],
  );

  Future<void> removeByOrder(int orderLocalId) => _db.delete(
    SyncQueueTable.name,
    where: '${SyncQueueTable.orderLocalId} = ?',
    whereArgs: [orderLocalId],
  );
}
