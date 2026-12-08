import 'dart:async';

import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_filter.dart';
import 'package:field_orders/modules/orders/models/order_item.dart';
import 'package:field_orders/modules/orders/models/order_rule_exception.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/orders_api.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/database/orders_dao.dart';
import 'package:field_orders/shared/models/local_uuid.dart';
import 'package:field_orders/shared/models/sync_operation.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/network/api_constants.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Offline-first: a lista vem sempre do SQLite; toda alteração grava local e
/// entra na fila de sync na mesma transação e avisa [localChanges].
class OrdersRepository {
  OrdersRepository(this._dao, this._api);

  static const onlyDraftEditsMessage =
      'Só pedidos em rascunho podem ser editados.';
  static const onlyDraftDeletesMessage =
      'Só pedidos em rascunho podem ser excluídos.';
  static const conflictPendingMessage =
      'Resolva o conflito deste pedido antes de alterá-lo.';
  final OrdersDao _dao;
  final OrdersApi _api;
  final _localChanges = StreamController<void>.broadcast();

  /// Emite a cada alteração local da fila; o sync escuta para enviar na hora.
  Stream<void> get localChanges => _localChanges.stream;

  void dispose() => _localChanges.close();

  Future<List<Order>> fetchPage({
    required String ownerUserUuid,
    required int page,
    OrderFilter? status,
    String? customerUuid,
  }) async {
    final rows = await _dao.fetchPage(
      ownerUserUuid: ownerUserUuid,
      limit: ApiConstants.defaultPageSize,
      offset: (page - 1) * ApiConstants.defaultPageSize,
      status: status?.status?.name,
      syncStatuses: [...?status?.syncStatuses.map((sync) => sync.name)],
      customerUuid: customerUuid,
    );
    return rows.map(Order.fromRow).toList();
  }

  Future<bool> refresh({
    required String ownerUserUuid,
    required int page,
    required bool Function() canContinue,
    String? customerUuid,
  }) async {
    if (customerUuid != null && LocalUuid.isLocal(customerUuid)) return false;

    final cached = await _dao.fetchSyncedRefs(
      ownerUserUuid: ownerUserUuid,
      customerUuid: customerUuid,
    );
    final response = await _api.list(page: page, customerUuid: customerUuid);
    for (final order in response.data) {
      if (!canContinue()) return false;
      await _dao.upsertFromServer(
        ownerUserUuid: ownerUserUuid,
        order: order.toRow(),
      );
    }
    final hasNextPage = response.meta?.hasNextPage ?? false;
    if (!canContinue()) return false;
    await _dao.deleteSynced(
      _missingFromPage(
        cached,
        response.data,
        page: page,
        hasNextPage: hasNextPage,
      ),
    );
    return hasNextPage;
  }

  static List<int> _missingFromPage(
    List<Map<String, Object?>> cached,
    List<Order> served, {
    required int page,
    required bool hasNextPage,
  }) {
    if (served.isEmpty && (page > 1 || hasNextPage)) return const [];
    final servedUuids = {for (final order in served) order.serverUuid};
    final dates = [for (final order in served) order.createdAt];
    final newest = page == 1
        ? null
        : dates.reduce((a, b) => a.isAfter(b) ? a : b);
    final oldest = hasNextPage
        ? dates.reduce((a, b) => a.isBefore(b) ? a : b)
        : null;
    return [
      for (final row in cached)
        if (!servedUuids.contains(row[OrdersTable.serverUuid]))
          if (_isBetween(
            DateTime.parse(row[OrdersTable.createdAt]! as String),
            oldest,
            newest,
          ))
            row[OrdersTable.localId]! as int,
    ];
  }

  static bool _isBetween(DateTime date, DateTime? oldest, DateTime? newest) =>
      (oldest == null || date.isAfter(oldest)) &&
      (newest == null || date.isBefore(newest));

  Future<Order?> findOrder(int localId, {required String ownerUserUuid}) async {
    final row = await _dao.findByLocalId(localId, ownerUserUuid: ownerUserUuid);
    if (row == null) return null;
    return Order.fromRow(row, items: await _dao.fetchItems(localId));
  }

  Future<Order> refreshOrder({
    required String ownerUserUuid,
    required Order order,
    required bool Function() canContinue,
  }) async {
    final serverUuid = order.serverUuid;
    if (serverUuid == null) return order;
    final serverOrder = await _api.get(serverUuid);
    if (!canContinue()) return order;
    await _dao.upsertFromServer(
      ownerUserUuid: ownerUserUuid,
      order: serverOrder.toRow(),
      items: _itemRows(serverOrder.items),
    );
    return (await findOrder(order.localId!, ownerUserUuid: ownerUserUuid))!;
  }

  Future<int> create({
    required User user,
    required Customer customer,
    String? notes,
    required List<OrderItem> items,
    bool shouldSend = false,
  }) async {
    final now = DateTime.now().toUtc();
    final order = Order(
      status: shouldSend ? OrderStatus.sent : OrderStatus.draft,
      customerUuid: customer.uuid,
      customerName: customer.name,
      customerDocument: customer.document,
      sellerUuid: user.uuid,
      sellerName: user.name,
      notes: notes,
      total: Order.totalOf(items),
      createdAt: now,
      updatedAt: now,
      items: items,
    );
    final localId = await _dao.saveLocal(
      ownerUserUuid: user.uuid,
      order: order.toRow(),
      items: _itemRows(items),
      operation: SyncOperation.create,
      payload: _payload(order),
      shouldEnqueueSend: shouldSend,
    );
    _localChanges.add(null);
    return localId;
  }

  Future<void> update({
    required User user,
    required Order order,
    bool shouldSend = false,
  }) async {
    final current = await _findForChange(
      order.localId!,
      ownerUserUuid: user.uuid,
      isRejectedAllowed: true,
      isConflictAllowed: true,
    );
    if (!current.canEdit) {
      throw const OrderRuleException(onlyDraftEditsMessage);
    }
    final isUnresolved =
        current.isRejected || current.syncStatus == SyncStatus.conflict;
    if (shouldSend) {
      _checkStatusChange(current, user, OrderStatus.sent, OrderStatus.draft);
    }

    final edited = current.copyWith(
      status: shouldSend ? OrderStatus.sent : OrderStatus.draft,
      customerUuid: order.customerUuid,
      customerName: order.customerName,
      customerDocument: order.customerDocument,
      notes: order.notes,
      shouldClearNotes: order.notes == null,
      items: order.items,
      total: Order.totalOf(order.items),
      version: current.serverSnapshot?.version,
      updatedAt: DateTime.now().toUtc(),
    );
    await _dao.saveLocal(
      ownerUserUuid: user.uuid,
      order: edited.toRow(),
      items: _itemRows(edited.items),
      operation: current.isRejected && current.isCreatedOffline
          ? SyncOperation.create
          : SyncOperation.update,
      payload: _payload(edited),
      shouldReplaceQueued: isUnresolved,
      shouldEnqueueSend: shouldSend,
    );
    _localChanges.add(null);
  }

  Future<void> changeStatus({
    required User user,
    required int localId,
    required OrderStatus status,
  }) async {
    final current = await _findForChange(localId, ownerUserUuid: user.uuid);
    _checkStatusChange(current, user, status, current.status);
    await _dao.saveLocal(
      ownerUserUuid: user.uuid,
      order: {
        OrdersTable.localId: localId,
        OrdersTable.status: status.name,
        OrdersTable.updatedAt: DateTime.now().toUtc().toIso8601String(),
      },
      operation: SyncOperation.status,
      payload: {'status': status.name},
    );
    _localChanges.add(null);
  }

  Future<void> delete({required User user, required int localId}) async {
    final current = await _findForChange(
      localId,
      ownerUserUuid: user.uuid,
      isRejectedAllowed: true,
    );
    if (!current.canEdit) {
      throw const OrderRuleException(onlyDraftDeletesMessage);
    }
    if (current.isCreatedOffline) {
      await _dao.deleteUnsent(ownerUserUuid: user.uuid, localId: localId);
    } else {
      await _dao.saveLocal(
        ownerUserUuid: user.uuid,
        order: {OrdersTable.localId: localId},
        operation: SyncOperation.delete,
        payload: const {},
        shouldReplaceQueued: true,
      );
    }
    _localChanges.add(null);
  }

  Future<void> resolveKeepMine(
    Order order, {
    required String ownerUserUuid,
  }) async {
    await _dao.resolveConflictKeepLocal(
      order.localId!,
      ownerUserUuid: ownerUserUuid,
      serverVersion: order.serverSnapshot?.version,
    );
    _localChanges.add(null);
  }

  Future<void> resolveUseServer(
    Order order, {
    required String ownerUserUuid,
  }) async {
    final serverUuid = order.serverUuid;
    final snapshot =
        order.serverSnapshot ??
        (serverUuid == null ? null : await _api.get(serverUuid));
    if (snapshot == null) {
      await _dao.delete(order.localId!, ownerUserUuid: ownerUserUuid);
      _localChanges.add(null);
      return;
    }
    await _dao.resolveConflictUseServer(
      order.localId!,
      ownerUserUuid: ownerUserUuid,
      serverOrder: snapshot.toRow(),
      items: _itemRows(snapshot.items),
    );
    _localChanges.add(null);
  }

  Future<Order> _findForChange(
    int localId, {
    required String ownerUserUuid,
    bool isRejectedAllowed = false,
    bool isConflictAllowed = false,
  }) async {
    final order = Order.fromRow(
      (await _dao.findByLocalId(localId, ownerUserUuid: ownerUserUuid))!,
    );
    final blocked = switch (order.syncStatus) {
      SyncStatus.conflict => !isConflictAllowed,
      SyncStatus.rejected => !isRejectedAllowed,
      _ => false,
    };
    if (blocked) {
      throw const OrderRuleException(conflictPendingMessage);
    }
    return order;
  }

  static void _checkStatusChange(
    Order order,
    User user,
    OrderStatus target,
    OrderStatus from,
  ) {
    final reason = order
        .copyWith(status: from)
        .statusChangeBlockReason(user, target);
    if (reason != null) throw OrderRuleException(reason);
  }

  static List<Map<String, Object?>> _itemRows(List<OrderItem> items) => [
    for (var i = 0; i < items.length; i++)
      items[i].copyWith(position: i + 1).toMap(),
  ];

  static Map<String, Object?> _payload(Order order) => {
    'customer_uuid': order.customerUuid,
    'notes': order.notes,
    'items': [
      for (final item in order.items)
        {'product_uuid': item.productUuid, 'quantity': item.quantity},
    ],
  };
}

final ordersRepositoryProvider = Provider<OrdersRepository>((ref) {
  final repository = OrdersRepository(
    ref.watch(ordersDaoProvider),
    ref.watch(ordersApiProvider),
  );
  ref.onDispose(repository.dispose);
  return repository;
});
