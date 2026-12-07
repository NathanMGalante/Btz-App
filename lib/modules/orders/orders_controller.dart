import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/models/order_filter.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_rule_exception.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/modules/orders/orders_state.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/settings_dao.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';

/// Pedido aberto no detalhe; [notice] avisa quando a atualização online
/// falhou e o pedido veio do cache.
typedef OrderDetail = ({Order? order, String? notice});

/// Lista, detalhe, mudança de status e conflito. As regras ficam no
/// [OrdersRepository]; o envio começa sozinho pelo `localChanges`.
class OrdersController extends Notifier<OrdersState> {
  @override
  OrdersState build() {
    // Troca de usuário (ou logout) zera a escolha em memória: o cliente de
    // um não passa para o outro no mesmo aparelho.
    final userUuid = ref.watch(
      sessionControllerProvider.select((session) => session.user?.uuid),
    );
    // Rebuild (havia estado) com usuário logado: carrega a preferência dele;
    // no 1º build quem carrega é a aba.
    if (stateOrNull != null && userUuid != null) {
      unawaited(Future.microtask(loadLastCustomer));
    }
    return const OrdersState();
  }

  OrdersRepository get _repository => ref.read(ordersRepositoryProvider);

  /// Mesmo critério do envio da fila: dono ainda logado e fora do Sair.
  bool _isSessionOf(String userUuid) =>
      ref.read(syncControllerProvider.notifier).isSessionOf(userUuid);

  void setStatusFilter(OrderFilter? filter) =>
      state = OrdersState(customer: state.customer, statusFilter: filter);

  /// Último cliente escolhido pelo usuário. Se saiu do cache, esquece a
  /// preferência e a aba volta a pedir um cliente.
  Future<void> loadLastCustomer() async {
    final userUuid = ref.read(sessionControllerProvider).user!.uuid;
    final settings = ref.read(settingsDaoProvider);
    final uuid = await settings.read(userUuid, SettingsKeys.lastCustomerUuid);
    if (uuid == null) return;
    final customer = await ref
        .read(customersRepositoryProvider)
        .findByUuid(uuid);
    // Escolha feita enquanto lia (ex.: "Ver pedidos") vence a preferência;
    // troca de usuário durante a leitura descarta o cliente do anterior.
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

  /// Troca o cliente da lista e grava como preferência do usuário.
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

  /// Cliente editado: se é o escolhido, o seletor mostra os dados novos.
  void refreshSelectedCustomer(Customer customer) {
    if (state.customer?.uuid != customer.uuid) return;
    state = OrdersState(customer: customer, statusFilter: state.statusFilter);
  }

  /// Página de clientes do cache local para o picker (funciona offline).
  Future<List<Customer>> fetchCustomers(int page, String search) => ref
      .read(customersRepositoryProvider)
      .fetchPage(page: page, search: search);

  /// Página dos pedidos do cliente escolhido, lida do SQLite (pendentes
  /// locais entram). Online, sem filtro de status e com sessão válida,
  /// baixa antes a página do servidor filtrada pelo cliente; falha vai para
  /// [onRefreshError] e a lista segue com o cache.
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

  /// Pedido completo (com itens e versão do servidor em conflito).
  Future<Order?> findOrder(int localId) =>
      _repository.findOrder(localId, ownerUserUuid: _userUuid);

  /// Cache primeiro; online, atualiza com `GET /orders/{uuid}`.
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

  /// Lança [OrderRuleException] quando a regra não permite.
  Future<void> changeStatus(int localId, OrderStatus status) =>
      _repository.changeStatus(
        user: ref.read(sessionControllerProvider).user!,
        localId: localId,
        status: status,
      );

  /// Só rascunho; lança [OrderRuleException] quando a regra não permite.
  Future<void> deleteOrder(Order order) => _repository.delete(
    user: ref.read(sessionControllerProvider).user!,
    localId: order.localId!,
  );

  /// [shouldKeepMine] = "Manter a minha"; senão "Usar a do servidor".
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
