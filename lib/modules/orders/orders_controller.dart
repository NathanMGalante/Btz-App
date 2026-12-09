import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/models/order_filter.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/modules/orders/orders_state.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/settings_dao.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';

typedef OrderDetail = ({Order? order, String? notice});

class OrdersController extends Notifier<OrdersState> {
  @override
  OrdersState build() {
    final userUuid = ref.watch(
      sessionControllerProvider.select((session) => session.user?.uuid),
    );
    if (stateOrNull != null && userUuid != null) {
      unawaited(Future.microtask(loadLastCustomer));
    }
    return const OrdersState();
  }

  OrdersRepository get _repository => ref.read(ordersRepositoryProvider);

  bool _isSessionOf(String userUuid) =>
      ref.read(syncControllerProvider.notifier).isSessionOf(userUuid);

  void setStatusFilter(OrderFilter? filter) =>
      state = OrdersState(customer: state.customer, statusFilter: filter);

  Future<void> loadLastCustomer() async {
    final userUuid = ref.read(sessionControllerProvider).user!.uuid;
    final settings = ref.read(settingsDaoProvider);
    final uuid = await settings.read(userUuid, SettingsKeys.lastCustomerUuid);
    if (uuid == null) return;
    final customer = await ref
        .read(customersRepositoryProvider)
        .findByUuid(uuid);
    if (state.customer != null ||
        ref.read(sessionControllerProvider).user?.uuid != userUuid) {
      return;
    }
    if (customer == null) {
      await settings.delete(userUuid, SettingsKeys.lastCustomerUuid);
      return;
    }
    state = OrdersState(customer: customer, statusFilter: state.statusFilter);
  }

  Future<void> selectCustomer(Customer customer) async {
    state = OrdersState(customer: customer, statusFilter: state.statusFilter);
    await ref
        .read(settingsDaoProvider)
        .write(
          ref.read(sessionControllerProvider).user!.uuid,
          SettingsKeys.lastCustomerUuid,
          customer.uuid,
        );
  }

  void refreshSelectedCustomer(Customer customer) {
    if (state.customer?.uuid != customer.uuid) return;
    state = OrdersState(customer: customer, statusFilter: state.statusFilter);
  }

  Future<List<Customer>> fetchCustomers(int page, String search) => ref
      .read(customersRepositoryProvider)
      .fetchPage(page: page, search: search);

  Future<List<Order>> fetchPage(
    int page, {
    required void Function(String message) onRefreshError,
  }) async {
    final customerUuid = state.customer?.uuid;
    if (customerUuid == null) return const [];
    final user = ref.read(sessionControllerProvider).user!;
    if (state.statusFilter == null && await _canRefresh()) {
      try {
        await _repository.refresh(
          ownerUserUuid: user.uuid,
          page: page,
          customerUuid: customerUuid,
          canContinue: () => _isSessionOf(user.uuid),
        );
        ref.read(syncControllerProvider.notifier).markSynced(user.uuid);
      } on ApiException catch (error) {
        onRefreshError(error.message);
      }
    }
    return _repository.fetchPage(
      ownerUserUuid: user.uuid,
      page: page,
      status: state.statusFilter,
      customerUuid: customerUuid,
    );
  }

  Future<Order?> findOrder(int localId) =>
      _repository.findOrder(localId, ownerUserUuid: _userUuid);

  Future<OrderDetail> loadOrder(int localId) async {
    final order = await _repository.findOrder(
      localId,
      ownerUserUuid: _userUuid,
    );
    if (order == null || order.serverUuid == null || !await _canRefresh()) {
      return (order: order, notice: null);
    }
    try {
      final user = ref.read(sessionControllerProvider).user!;
      return (
        order: await _repository.refreshOrder(
          ownerUserUuid: user.uuid,
          order: order,
          canContinue: () => _isSessionOf(user.uuid),
        ),
        notice: null,
      );
    } on ApiException catch (error) {
      return (
        order: order,
        notice: '${error.message} Mostrando dados salvos no aparelho.',
      );
    }
  }

  Future<void> changeStatus(int localId, OrderStatus status) =>
      _repository.changeStatus(
        user: ref.read(sessionControllerProvider).user!,
        localId: localId,
        status: status,
      );

  Future<void> deleteOrder(Order order) => _repository.delete(
    user: ref.read(sessionControllerProvider).user!,
    localId: order.localId!,
  );

  Future<void> resolveConflict(Order order, {required bool shouldKeepMine}) =>
      shouldKeepMine
      ? _repository.resolveKeepMine(order, ownerUserUuid: _userUuid)
      : _repository.resolveUseServer(order, ownerUserUuid: _userUuid);

  String get _userUuid => ref.read(sessionControllerProvider).user!.uuid;

  Future<bool> _canRefresh() async =>
      ref.read(sessionControllerProvider).canSync &&
      await ref.read(connectivityServiceProvider).isOnline();
}

final ordersControllerProvider =
    NotifierProvider.autoDispose<OrdersController, OrdersState>(
      OrdersController.new,
    );
