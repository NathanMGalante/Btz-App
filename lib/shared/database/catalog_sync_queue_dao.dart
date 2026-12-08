import 'dart:convert';

import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/database/settings_dao.dart';
import 'package:field_orders/shared/models/catalog_entity.dart';
import 'package:field_orders/shared/models/catalog_operation.dart';
import 'package:field_orders/shared/models/local_uuid.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:sqflite/sqflite.dart';

class CatalogSyncQueueDao {
  const CatalogSyncQueueDao(this._db);

  final DatabaseExecutor _db;

  static const String _byEntityUuid = '${CatalogSyncQueueTable.entityUuid} = ?';

  Future<int> enqueue({
    required String ownerUserUuid,
    required CatalogEntity entity,
    required String entityUuid,
    required CatalogOperation operation,
    required Map<String, Object?> payload,
  }) => _db.insert(CatalogSyncQueueTable.name, {
    CatalogSyncQueueTable.ownerUserUuid: ownerUserUuid,
    CatalogSyncQueueTable.entity: entity.name,
    CatalogSyncQueueTable.entityUuid: entityUuid,
    CatalogSyncQueueTable.operation: operation.name,
    CatalogSyncQueueTable.payload: jsonEncode(payload),
    CatalogSyncQueueTable.createdAt: DateTime.now().toUtc().toIso8601String(),
  });

  Future<Map<String, Object?>?> peek(
    String ownerUserUuid, {
    Set<String> skipEntityUuids = const {},
  }) async {
    final skipPlaceholders = List.filled(
      skipEntityUuids.length,
      '?',
    ).join(', ');
    final rejected = [
      for (final entity in CatalogEntity.values)
        'AND NOT EXISTS (SELECT 1 FROM ${entity.table} t WHERE '
            'q.${CatalogSyncQueueTable.entity} = ? AND '
            't.${CustomersTable.uuid} = q.${CatalogSyncQueueTable.entityUuid} '
            'AND t.${CustomersTable.syncStatus} = ?) ',
    ].join();
    final rows = await _db.rawQuery(
      'SELECT q.* FROM ${CatalogSyncQueueTable.name} q '
      'WHERE q.${CatalogSyncQueueTable.ownerUserUuid} = ? '
      '$rejected'
      '${skipEntityUuids.isEmpty ? '' : 'AND q.${CatalogSyncQueueTable.entityUuid} NOT IN ($skipPlaceholders) '}'
      'ORDER BY q.${CatalogSyncQueueTable.id} LIMIT 1',
      [
        ownerUserUuid,
        for (final entity in CatalogEntity.values) ...[
          entity.name,
          SyncStatus.conflict.name,
        ],
        ...skipEntityUuids,
      ],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return {
      ...row,
      CatalogSyncQueueTable.payload: jsonDecode(
        row[CatalogSyncQueueTable.payload]! as String,
      ),
    };
  }

  Future<int> countPending(String ownerUserUuid, {SyncStatus? status}) async {
    final withStatus = [
      for (final entity in CatalogEntity.values)
        'EXISTS (SELECT 1 FROM ${entity.table} t WHERE '
            'q.${CatalogSyncQueueTable.entity} = ? AND '
            't.${CustomersTable.uuid} = q.${CatalogSyncQueueTable.entityUuid} '
            'AND t.${CustomersTable.syncStatus} = ?)',
    ].join(' OR ');
    final rows = await _db.rawQuery(
      'SELECT COUNT(DISTINCT q.${CatalogSyncQueueTable.entityUuid}) AS total '
      'FROM ${CatalogSyncQueueTable.name} q '
      'WHERE q.${CatalogSyncQueueTable.ownerUserUuid} = ? '
      '${status == null ? '' : 'AND ($withStatus)'}',
      [
        ownerUserUuid,
        if (status != null)
          for (final entity in CatalogEntity.values) ...[
            entity.name,
            status.name,
          ],
      ],
    );
    return rows.first['total']! as int;
  }

  Future<bool> has(String entityUuid, {CatalogOperation? operation}) async {
    final rows = await _db.query(
      CatalogSyncQueueTable.name,
      columns: [CatalogSyncQueueTable.id],
      where: operation == null
          ? _byEntityUuid
          : '$_byEntityUuid AND ${CatalogSyncQueueTable.operation} = ?',
      whereArgs: [entityUuid, ?operation?.name],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<bool> replacePayload(
    String ownerUserUuid,
    String entityUuid,
    Map<String, Object?> payload,
  ) async {
    final changed = await _db.update(
      CatalogSyncQueueTable.name,
      {CatalogSyncQueueTable.payload: jsonEncode(payload)},
      where:
          '$_byEntityUuid AND ${CatalogSyncQueueTable.ownerUserUuid} = ? '
          'AND ${CatalogSyncQueueTable.operation} IN (?, ?)',
      whereArgs: [
        entityUuid,
        ownerUserUuid,
        CatalogOperation.create.name,
        CatalogOperation.update.name,
      ],
    );
    return changed > 0;
  }

  Future<bool> keepIfEdited(int id, Map<String, Object?> sentPayload) async {
    final changed = await _db.update(
      CatalogSyncQueueTable.name,
      {CatalogSyncQueueTable.operation: CatalogOperation.update.name},
      where:
          '${CatalogSyncQueueTable.id} = ? AND '
          '${CatalogSyncQueueTable.payload} <> ?',
      whereArgs: [id, jsonEncode(sentPayload)],
    );
    return changed > 0;
  }

  Future<void> remove(int id) => _db.delete(
    CatalogSyncQueueTable.name,
    where: '${CatalogSyncQueueTable.id} = ?',
    whereArgs: [id],
  );

  Future<void> removeByEntity(String entityUuid) => _db.delete(
    CatalogSyncQueueTable.name,
    where: _byEntityUuid,
    whereArgs: [entityUuid],
  );

  Future<void> deleteOwnerData(String ownerUserUuid) async {
    for (final entity in CatalogEntity.values) {
      await _db.rawDelete(
        'DELETE FROM ${entity.table} WHERE ${CustomersTable.uuid} IN ('
        'SELECT ${CatalogSyncQueueTable.entityUuid} '
        'FROM ${CatalogSyncQueueTable.name} '
        'WHERE ${CatalogSyncQueueTable.ownerUserUuid} = ? '
        'AND ${CatalogSyncQueueTable.entity} = ?) '
        'AND ${CustomersTable.uuid} NOT IN ('
        'SELECT ${CatalogSyncQueueTable.entityUuid} '
        'FROM ${CatalogSyncQueueTable.name} '
        'WHERE ${CatalogSyncQueueTable.ownerUserUuid} <> ?)',
        [ownerUserUuid, entity.name, ownerUserUuid],
      );
    }
    await _db.delete(
      CatalogSyncQueueTable.name,
      where: '${CatalogSyncQueueTable.ownerUserUuid} = ?',
      whereArgs: [ownerUserUuid],
    );
  }
}

abstract class CatalogEntityDao {
  const CatalogEntityDao(this._db, this._entity);

  static const String _uuid = CustomersTable.uuid;
  static const String _syncStatus = CustomersTable.syncStatus;
  static const String _serverSnapshot = CustomersTable.serverSnapshot;
  static const String _conflictReason = CustomersTable.conflictReason;
  static const String _byUuid = '$_uuid = ?';

  final Database _db;
  final CatalogEntity _entity;

  Future<void> upsertAll(List<Map<String, Object?>> rows) async {
    final batch = _db.batch();
    for (final row in rows) {
      batch.update(
        _entity.table,
        row,
        where: '$_byUuid AND $_syncStatus = ?',
        whereArgs: [row[_uuid], SyncStatus.synced.name],
      );
      batch.insert(
        _entity.table,
        row,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<String> saveLocal({
    required String ownerUserUuid,
    required Map<String, Object?> row,
    required CatalogOperation operation,
    required Map<String, Object?> payload,
  }) {
    if (operation == CatalogOperation.delete) {
      throw ArgumentError.value(operation, 'operation', 'use deleteLocal');
    }
    return _db.transaction((txn) async {
      final isCreate = operation == CatalogOperation.create;
      final uuid = isCreate ? LocalUuid.generate() : row[_uuid]! as String;
      final values = {
        ...row,
        _uuid: uuid,
        _syncStatus: SyncStatus.pending.name,
        _serverSnapshot: null,
        _conflictReason: null,
      };
      final queue = CatalogSyncQueueDao(txn);
      if (isCreate) {
        await txn.insert(_entity.table, values);
      } else {
        final changed = await txn.update(
          _entity.table,
          values,
          where: _byUuid,
          whereArgs: [uuid],
        );
        if (changed == 0) throw StateError('${_entity.name} $uuid não existe');
        if (await queue.replacePayload(ownerUserUuid, uuid, payload)) {
          return uuid;
        }
      }
      await queue.enqueue(
        ownerUserUuid: ownerUserUuid,
        entity: _entity,
        entityUuid: uuid,
        operation: operation,
        payload: payload,
      );
      return uuid;
    });
  }

  Future<void> confirmCreate({
    required String ownerUserUuid,
    required int queueId,
    required String tempUuid,
    required Map<String, Object?> sentPayload,
    required Map<String, Object?> serverRow,
  }) => _db.transaction((txn) async {
    final serverUuid = serverRow[_uuid]! as String;
    final queue = CatalogSyncQueueDao(txn);
    if (!await queue.keepIfEdited(queueId, sentPayload)) {
      await queue.remove(queueId);
    }
    await _replaceReferences(txn, tempUuid, serverUuid);
    final local = await txn.query(
      _entity.table,
      columns: [_uuid],
      where: _byUuid,
      whereArgs: [tempUuid],
      limit: 1,
    );
    if (local.isEmpty) {
      if (_entity == CatalogEntity.product) {
        await queue.enqueue(
          ownerUserUuid: ownerUserUuid,
          entity: _entity,
          entityUuid: serverUuid,
          operation: CatalogOperation.delete,
          payload: const {},
        );
      }
      return;
    }
    await txn.delete(_entity.table, where: _byUuid, whereArgs: [serverUuid]);
    await txn.update(
      _entity.table,
      await queue.has(serverUuid) ? {_uuid: serverUuid} : _synced(serverRow),
      where: _byUuid,
      whereArgs: [tempUuid],
    );
  });

  Future<void> confirmSync({
    required int queueId,
    required String uuid,
    required Map<String, Object?> sentPayload,
    required Map<String, Object?> serverRow,
  }) => _db.transaction((txn) async {
    final queue = CatalogSyncQueueDao(txn);
    if (!await queue.keepIfEdited(queueId, sentPayload)) {
      await queue.remove(queueId);
    }
    if (await queue.has(uuid)) return;
    await txn.update(
      _entity.table,
      _synced(serverRow),
      where: _byUuid,
      whereArgs: [uuid],
    );
  });

  Future<int> markConflict(
    String uuid,
    Map<String, Object?>? serverSnapshot, {
    String? reason,
  }) => _db.update(
    _entity.table,
    {
      _syncStatus: SyncStatus.conflict.name,
      _serverSnapshot: serverSnapshot == null
          ? null
          : jsonEncode(serverSnapshot),
      _conflictReason: reason,
    },
    where: _byUuid,
    whereArgs: [uuid],
  );

  Map<String, Object?> _synced(Map<String, Object?> serverRow) => {
    ...serverRow,
    _syncStatus: SyncStatus.synced.name,
    _serverSnapshot: null,
    _conflictReason: null,
  };

  Future<void> useServer({
    required String uuid,
    required Map<String, Object?> serverRow,
  }) => _db.transaction((txn) async {
    final serverUuid = serverRow[_uuid]! as String;
    final queue = CatalogSyncQueueDao(txn);
    await queue.removeByEntity(uuid);
    if (serverUuid != uuid) {
      await _replaceReferences(txn, uuid, serverUuid);
      await txn.delete(_entity.table, where: _byUuid, whereArgs: [uuid]);
    }
    if (await queue.has(serverUuid)) return;
    await txn.delete(_entity.table, where: _byUuid, whereArgs: [serverUuid]);
    await txn.insert(_entity.table, _synced(serverRow));
  });

  Future<void> _replaceReferences(
    Transaction txn,
    String tempUuid,
    String serverUuid,
  ) async {
    await txn.update(
      CatalogSyncQueueTable.name,
      {CatalogSyncQueueTable.entityUuid: serverUuid},
      where: '${CatalogSyncQueueTable.entityUuid} = ?',
      whereArgs: [tempUuid],
    );
    await txn.rawUpdate(
      'UPDATE ${SyncQueueTable.name} SET ${SyncQueueTable.payload} = '
      'REPLACE(${SyncQueueTable.payload}, ?, ?) '
      'WHERE instr(${SyncQueueTable.payload}, ?) > 0',
      [tempUuid, serverUuid, tempUuid],
    );
    switch (_entity) {
      case CatalogEntity.customer:
        await txn.update(
          OrdersTable.name,
          {OrdersTable.customerUuid: serverUuid},
          where: '${OrdersTable.customerUuid} = ?',
          whereArgs: [tempUuid],
        );
        await txn.update(
          AppSettingsTable.name,
          {AppSettingsTable.value: serverUuid},
          where:
              '${AppSettingsTable.key} = ? AND ${AppSettingsTable.value} = ?',
          whereArgs: [SettingsKeys.lastCustomerUuid, tempUuid],
        );
      case CatalogEntity.product:
        await txn.update(
          OrderItemsTable.name,
          {OrderItemsTable.productUuid: serverUuid},
          where: '${OrderItemsTable.productUuid} = ?',
          whereArgs: [tempUuid],
        );
    }
  }
}
