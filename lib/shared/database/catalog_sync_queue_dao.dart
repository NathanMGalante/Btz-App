import 'dart:convert';

import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/database/settings_dao.dart';
import 'package:field_orders/shared/models/catalog_entity.dart';
import 'package:field_orders/shared/models/catalog_operation.dart';
import 'package:field_orders/shared/models/local_uuid.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:sqflite/sqflite.dart';

/// Fila FIFO de clientes/produtos (R5), enviada antes da fila de pedidos.
/// Aceita [Transaction] para gravar junto com o item.
class CatalogSyncQueueDao {
  const CatalogSyncQueueDao(this._db);

  final DatabaseExecutor _db;

  static const String _byEntityUuid = '${CatalogSyncQueueTable.entityUuid} = ?';

  /// Põe a alteração no fim da fila; payload vai como JSON.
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

  /// Entrada mais antiga do usuário, com `payload` decodificado. Pula itens
  /// recusados (`conflict`) e os de [skipEntityUuids] (falharam neste envio).
  /// Relê a cada passo: [CatalogEntityDao.confirmCreate] troca o uuid das
  /// entradas seguintes.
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

  /// Quantos clientes/produtos do usuário estão na fila (conta itens).
  /// [status] filtra pelo `sync_status` do item: `pending` = aguardando
  /// envio, `conflict` = Erro/Conflito; nulo = tudo que não foi enviado.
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

  /// Se o item tem entrada na fila ([operation] nula = qualquer uma).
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

  /// Troca o payload do create/update ainda não enviado do item do usuário.
  /// Retorna se havia essa entrada: sem ela, quem chama enfileira um update.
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

  /// Edição chegou enquanto a entrada [id] estava no servidor: ela fica na
  /// fila como update com o payload novo. Retorna se ficou.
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

  /// Tira a entrada confirmada pelo servidor.
  Future<void> remove(int id) => _db.delete(
    CatalogSyncQueueTable.name,
    where: '${CatalogSyncQueueTable.id} = ?',
    whereArgs: [id],
  );

  /// Limpa todas as entradas do item.
  Future<void> removeByEntity(String entityUuid) => _db.delete(
    CatalogSyncQueueTable.name,
    where: _byEntityUuid,
    whereArgs: [entityUuid],
  );

  /// Logout "apagar": tira a fila do usuário e as linhas que ela alterou
  /// (criadas offline ou editadas; o refresh traz de volta as do servidor),
  /// salvo as que outro usuário também tem na fila.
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

/// Base de `CustomersDao` e `ProductsDao`: cache do servidor que também aceita
/// cadastro e edição offline, enfileirados em [CatalogSyncQueueDao].
abstract class CatalogEntityDao {
  const CatalogEntityDao(this._db, this._entity);

  // Clientes e produtos usam os mesmos nomes destas colunas.
  static const String _uuid = CustomersTable.uuid;
  static const String _syncStatus = CustomersTable.syncStatus;
  static const String _serverSnapshot = CustomersTable.serverSnapshot;
  static const String _conflictReason = CustomersTable.conflictReason;
  static const String _byUuid = '$_uuid = ?';

  final Database _db;
  final CatalogEntity _entity;

  /// Grava linhas do servidor (refresh, paginação). Linha `pending` ou
  /// `conflict` fica como está: a alteração local ainda não enviada vence.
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

  /// Grava item criado ou editado no aparelho e a entrada da fila numa
  /// transação; retorna o uuid. Create ganha uuid provisório ([LocalUuid]).
  /// Edição com create/update ainda na fila troca o payload dele (um envio só)
  /// e tira a recusa anterior.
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

  /// Servidor criou o item da entrada [queueId], enviada com [sentPayload].
  /// Numa transação troca [tempUuid] pelo uuid de [serverRow] no cache,
  /// pedidos, itens de pedido, filas e último cliente. Edição feita durante o
  /// POST segue na fila como update (só o uuid muda); senão grava [serverRow]
  /// como `synced`. Produto excluído durante o POST: enfileira o delete.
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
    // Refresh durante o POST pode ter gravado a linha do servidor.
    await txn.delete(_entity.table, where: _byUuid, whereArgs: [serverUuid]);
    await txn.update(
      _entity.table,
      await queue.has(serverUuid) ? {_uuid: serverUuid} : _synced(serverRow),
      where: _byUuid,
      whereArgs: [tempUuid],
    );
  });

  /// Servidor aceitou o update [queueId] enviado com [sentPayload]. Sem outra
  /// entrada do item na fila, grava [serverRow] e marca `synced`.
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

  /// Servidor recusou: a entrada fica na fila, pulada até nova edição
  /// ([saveLocal]) ou [useServer]. Com [serverSnapshot] (registro do
  /// servidor em JSON, ex.: duplicado do 409) é conflito; sem ele, "Erro"
  /// com [reason]. Retorna quantas linhas marcou (0 = item não existe mais).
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

  /// "Usar o do servidor": tira a fila de [uuid] e grava [serverRow] como
  /// `synced`. Create em conflito ([uuid] provisório, [serverRow] = registro
  /// que já usa o CNPJ/sku) some e tudo que apontava para ele (pedidos,
  /// filas, último cliente) passa a apontar para o existente, como em
  /// [confirmCreate]. Existente com alteração própria na fila fica como está.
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

  /// Uuid provisório é único: troca direta, inclusive dentro do JSON da fila
  /// de pedidos.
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
