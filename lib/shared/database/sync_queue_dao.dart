import 'dart:convert';

import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/models/sync_operation.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:sqflite/sqflite.dart';

/// Fila FIFO de envio (R6). Aceita [Transaction] para gravar junto com o pedido.
class SyncQueueDao {
  const SyncQueueDao(this._db);

  final DatabaseExecutor _db;

  /// Põe a alteração no fim da fila; payload vai como JSON.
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

  /// Entrada mais antiga do usuário, com `payload` já decodificado. Pula
  /// pedidos em conflito e os de [skipOrders] (falharam neste envio), para a
  /// fila seguir com os outros pedidos sem furar a ordem de cada um.
  Future<Map<String, Object?>?> peek(
    String ownerUserUuid, {
    Set<int> skipOrders = const {},
  }) async {
    // Um `?` por pedido pulado: lista entra só como parâmetro.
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

  /// Entradas do pedido ainda na fila.
  Future<int> countByOrder(int orderLocalId) async {
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS total FROM ${SyncQueueTable.name} '
      'WHERE ${SyncQueueTable.orderLocalId} = ?',
      [orderLocalId],
    );
    return rows.first['total']! as int;
  }

  /// Quantos pedidos do usuário estão na fila (conta pedidos, não entradas).
  /// [status] filtra pelo `sync_status` do pedido: `pending` = aguardando
  /// envio, `conflict` = Erro/Conflito; nulo = tudo que não foi enviado.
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

  /// Troca o payload do create ainda não enviado do pedido. Retorna se havia
  /// esse create: sem ele, quem chama enfileira um update.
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

  /// Edição chegou enquanto o create [id] estava no servidor: a entrada vira
  /// update com o payload novo em vez de sair da fila. Retorna se virou.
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

  /// Tira a entrada confirmada pelo servidor.
  Future<void> remove(int id) => _db.delete(
    SyncQueueTable.name,
    where: '${SyncQueueTable.id} = ?',
    whereArgs: [id],
  );

  /// Limpa todas as entradas do pedido (ex.: "Usar a do servidor").
  Future<void> removeByOrder(int orderLocalId) => _db.delete(
    SyncQueueTable.name,
    where: '${SyncQueueTable.orderLocalId} = ?',
    whereArgs: [orderLocalId],
  );
}
