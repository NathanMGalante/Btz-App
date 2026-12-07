import 'dart:async';

import 'package:field_orders/modules/orders/models/order_field.dart';
import 'package:field_orders/shared/session/session_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/models/order_item.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_rule_exception.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/orders_api.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/modules/sync/sync_state.dart';
import 'package:field_orders/shared/database/app_database.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/database/orders_dao.dart';
import 'package:field_orders/shared/database/sync_queue_dao.dart';
import 'package:field_orders/shared/models/sync_operation.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockOrdersApi extends Mock implements OrdersApi {}

final _seller = User(
  uuid: 'user-1',
  name: 'Bia',
  email: 'bia@example.com',
  type: UserType.seller,
  createdAt: DateTime(2026, 12, 2),
);

final _otherSeller = User(
  uuid: 'user-2',
  name: 'Caio',
  email: 'caio@example.com',
  type: UserType.seller,
  createdAt: DateTime(2026, 12, 2),
);

class _SignedInSession extends SessionController {
  @override
  SessionState build() =>
      SessionState(status: SessionStatus.authenticated, user: _seller);

  /// Outro usuário entra no mesmo aparelho.
  void switchTo(User user) =>
      state = SessionState(status: SessionStatus.authenticated, user: user);
}

void main() {
  sqfliteFfiInit();

  const coffee = OrderItem(
    productUuid: 'product-1',
    productName: 'Café Torrado 500g',
    quantity: 2,
    unitPrice: 18.90,
    position: 1,
  );

  late Database db;
  late OrdersDao ordersDao;
  late SyncQueueDao queueDao;
  late MockOrdersApi api;
  late OrdersRepository repository;
  late ProviderContainer container;

  Customer customer(String uuid) => Customer(
    uuid: uuid,
    name: 'Cliente $uuid',
    document: '11.222.333/0001-81',
    createdAt: DateTime(2026, 12, 3),
  );

  Order serverOrder({
    required String uuid,
    required String customerUuid,
    int version = 1,
    OrderStatus status = OrderStatus.draft,
  }) => Order(
    serverUuid: uuid,
    status: status,
    customerUuid: customerUuid,
    customerName: 'Cliente $customerUuid',
    sellerUuid: _seller.uuid,
    sellerName: _seller.name,
    notes: 'do servidor',
    total: 37.80,
    version: version,
    createdAt: DateTime.parse('2026-12-03T14:30:00-03:00'),
    updatedAt: DateTime.parse('2026-12-03T14:30:00-03:00'),
    items: const [coffee],
  );

  Future<int> createOffline(String customerUuid) => repository.create(
    user: _seller,
    customer: customer(customerUuid),
    items: [coffee],
  );

  Future<int> queueSize(int localId) => queueDao.countByOrder(localId);

  Future<SyncController> createController() async {
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        ordersApiProvider.overrideWithValue(api),
        isOnlineProvider.overrideWith((ref) => Stream.value(true)),
        sessionControllerProvider.overrideWith(_SignedInSession.new),
      ],
    );
    addTearDown(container.dispose);
    container.listen(syncControllerProvider, (_, _) {});
    await container.read(isOnlineProvider.future);
    return container.read(syncControllerProvider.notifier);
  }

  setUpAll(() async {
    registerFallbackValue(<String, dynamic>{});
    await initializeDateFormatting('pt_BR');
  });

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    ordersDao = OrdersDao(db);
    queueDao = SyncQueueDao(db);
    api = MockOrdersApi();
    repository = OrdersRepository(ordersDao, api);
  });
  tearDown(() => db.close());

  test('envia em ordem FIFO e remove cada item só após o 2xx', () async {
    final first = await createOffline('customer-a');
    final second = await createOffline('customer-b');
    final sent = <String>[];
    when(() => api.create(any())).thenAnswer((invocation) async {
      final payload = invocation.positionalArguments.first as Map;
      final customerUuid = payload['customer_uuid'] as String;
      sent.add(customerUuid);
      return serverOrder(
        uuid: 'server-$customerUuid',
        customerUuid: customerUuid,
      );
    });

    final controller = await createController();
    await controller.syncNow();

    expect(sent, ['customer-a', 'customer-b']);
    expect(await queueSize(first), 0);
    expect(await queueSize(second), 0);
    final order = (await repository.findOrder(
      first,
      ownerUserUuid: _seller.uuid,
    ))!;
    expect(order.serverUuid, 'server-customer-a');
    expect(order.version, 1);
    expect(order.syncStatus, SyncStatus.synced);
    expect(controller.state.lastError, isNull);
    expect(controller.state.pendingCount, 0);
    expect(controller.state.lastSyncedAt, isNotNull);
    expect(controller.state.lastSyncedLabel, startsWith('Atualizado em: '));
  });

  test('rótulo "Atualizado em: dd/MM/yyyy HH:mm"; nunca → null', () {
    expect(const SyncState().lastSyncedLabel, isNull);
    expect(
      SyncState(lastSyncedAt: DateTime(2026, 12, 5, 9, 7)).lastSyncedLabel,
      'Atualizado em: 05/12/2026 09:07',
    );
  });

  test('erro de um pedido não trava os outros e aparece no fim', () async {
    final rejected = await createOffline('customer-a');
    final accepted = await createOffline('customer-b');
    when(() => api.create(any())).thenAnswer((invocation) async {
      final payload = invocation.positionalArguments.first as Map;
      if (payload['customer_uuid'] == 'customer-a') {
        throw const ApiException(status: 422, message: 'Cliente inválido');
      }
      return serverOrder(uuid: 'server-b', customerUuid: 'customer-b');
    });

    final controller = await createController();
    await controller.syncNow();

    expect(await queueSize(accepted), 0);
    expect(await queueSize(rejected), 1);
    // Create recusado vira "Erro": sem snapshot e com o motivo.
    final order = (await repository.findOrder(
      rejected,
      ownerUserUuid: _seller.uuid,
    ))!;
    expect(order.syncStatus, SyncStatus.rejected);
    expect(order.serverSnapshot, isNull);
    expect(order.conflictReason, 'Cliente inválido');
    expect(await queueDao.peek(_seller.uuid), isNull);
    expect(controller.state.lastError, 'Cliente inválido');
    expect(controller.state.isSyncing, isFalse);
    // Em Erro não conta como aguardando envio: vai para "precisa de atenção".
    expect(controller.state.pendingCount, 0);
    expect(controller.state.attentionCount, 1);
  });

  test('edição antes do envio vai no próprio create', () async {
    final localId = await createOffline('customer-a');
    final draft = (await repository.findOrder(
      localId,
      ownerUserUuid: _seller.uuid,
    ))!;
    await repository.update(
      user: _seller,
      order: draft.copyWith(notes: 'editado offline'),
    );
    when(() => api.create(any())).thenAnswer(
      (_) async => serverOrder(uuid: 'order-1', customerUuid: 'customer-a'),
    );

    final controller = await createController();
    await controller.syncNow();

    final payload =
        verify(() => api.create(captureAny())).captured.single as Map;
    expect(payload['notes'], 'editado offline');
    verifyNever(() => api.update(any(), any()));
    expect(await queueSize(localId), 0);
  });

  test('pedido salvo online é enviado sem chamar syncNow', () async {
    when(() => api.create(any())).thenAnswer(
      (_) async => serverOrder(uuid: 'order-1', customerUuid: 'customer-a'),
    );
    final controller = await createController();
    await controller.syncNow();

    final localId = await container
        .read(ordersRepositoryProvider)
        .create(
          user: _seller,
          customer: customer('customer-a'),
          items: [coffee],
        );
    await untilCalled(() => api.create(any()));
    await pumpEventQueue();

    expect(await queueSize(localId), 0);
    expect(controller.state.pendingCount, 0);
    expect(controller.state.isSyncing, isFalse);
  });

  test('pedido salvo offline só atualiza pendingCount', () async {
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        ordersApiProvider.overrideWithValue(api),
        isOnlineProvider.overrideWith((ref) => Stream.value(false)),
        sessionControllerProvider.overrideWith(_SignedInSession.new),
      ],
    );
    addTearDown(container.dispose);
    container.listen(syncControllerProvider, (_, _) {});
    await container.read(isOnlineProvider.future);

    await container
        .read(ordersRepositoryProvider)
        .create(
          user: _seller,
          customer: customer('customer-a'),
          items: [coffee],
        );
    await pumpEventQueue();

    expect(container.read(syncControllerProvider).pendingCount, 1);
    verifyNever(() => api.create(any()));
  });

  test('pendingCount conta pedidos na fila do usuário', () async {
    await createOffline('customer-a');
    await createOffline('customer-b');
    when(() => api.create(any())).thenThrow(
      const ApiException(status: null, message: 'Sem conexão com o servidor.'),
    );

    final controller = await createController();
    await controller.syncNow();
    await controller.refreshPendingCount();

    expect(controller.state.pendingCount, 2);
  });

  test('erro inesperado libera isSyncing e vira lastError', () async {
    await createOffline('customer-a');
    when(() => api.create(any())).thenThrow(StateError('db fechado'));

    final controller = await createController();
    await controller.syncNow();

    expect(controller.state.isSyncing, isFalse);
    expect(controller.state.lastError, SyncController.unexpectedErrorMessage);
    expect(controller.state.lastSyncedAt, isNull);
  });

  test('falha de rede para a fila e mantém o item', () async {
    final localId = await createOffline('customer-a');
    when(() => api.create(any())).thenThrow(
      const ApiException(status: null, message: 'Sem conexão com o servidor.'),
    );

    final controller = await createController();
    await controller.syncNow();

    expect(await queueSize(localId), 1);
    expect(
      (await repository.findOrder(
        localId,
        ownerUserUuid: _seller.uuid,
      ))!.syncStatus,
      SyncStatus.pending,
    );
    expect(controller.state.lastError, 'Sem conexão com o servidor.');
  });

  test('401 preserva a fila sem marcar erro no item', () async {
    final localId = await createOffline('customer-a');
    when(() => api.create(any()))
        .thenThrow(const ApiException(status: 401, message: 'Não autenticado'));

    final controller = await createController();
    await controller.syncNow();

    final entry = (await queueDao.peek(_seller.uuid))!;
    expect(entry[SyncQueueTable.orderLocalId], localId);
  });

  test('409 com versão desatualizada vira conflito e a fila segue', () async {
    await ordersDao.upsertFromServer(
      ownerUserUuid: _seller.uuid,
      order: serverOrder(uuid: 'order-1', customerUuid: 'customer-a').toRow(),
    );
    final local = (await repository.fetchPage(
      ownerUserUuid: _seller.uuid,
      page: 1,
    )).single;
    await repository.update(
      user: _seller,
      order: local.copyWith(notes: 'editado offline', items: [coffee]),
    );
    when(() => api.update('order-1', any())).thenThrow(
      const ApiException(status: 409, message: 'Versão desatualizada'),
    );
    final other = await createOffline('customer-c');
    when(() => api.create(any())).thenAnswer(
      (_) async => serverOrder(uuid: 'order-2', customerUuid: 'customer-c'),
    );
    when(() => api.get('order-1')).thenAnswer(
      (_) async =>
          serverOrder(uuid: 'order-1', customerUuid: 'customer-b', version: 2),
    );

    final controller = await createController();
    await controller.syncNow();

    final order = (await repository.findOrder(
      local.localId!,
      ownerUserUuid: _seller.uuid,
    ))!;
    expect(await queueSize(other), 0);
    expect(order.syncStatus, SyncStatus.conflict);
    expect(order.conflictReason, isNull);
    expect(order.serverSnapshot?.version, 2);
    expect(order.differencesFrom(order.serverSnapshot!), {
      OrderField.customer,
      OrderField.notes,
    });
    expect(await queueSize(local.localId!), 1);
    expect(controller.state.lastError, isNull);

    await repository.resolveKeepMine(order, ownerUserUuid: _seller.uuid);
    final kept = (await repository.findOrder(
      local.localId!,
      ownerUserUuid: _seller.uuid,
    ))!;
    expect(kept.syncStatus, SyncStatus.pending);
    expect(kept.version, 2);
  });

  test('409 com mesma versão (E34) vira "Erro" com motivo', () async {
    await ordersDao.upsertFromServer(
      ownerUserUuid: _seller.uuid,
      order: serverOrder(uuid: 'order-1', customerUuid: 'customer-a').toRow(),
    );
    final local = (await repository.fetchPage(
      ownerUserUuid: _seller.uuid,
      page: 1,
    )).single;
    await repository.changeStatus(
      user: _seller,
      localId: local.localId!,
      status: OrderStatus.sent,
    );
    when(() => api.patchStatus('order-1', any())).thenThrow(
      const ApiException(status: 409, message: 'Transição não permitida'),
    );
    when(() => api.get('order-1')).thenAnswer(
      (_) async => serverOrder(uuid: 'order-1', customerUuid: 'customer-a'),
    );
    final other = await createOffline('customer-c');
    when(() => api.create(any())).thenAnswer(
      (_) async => serverOrder(uuid: 'order-2', customerUuid: 'customer-c'),
    );

    final controller = await createController();
    await controller.syncNow();

    final order = (await repository.findOrder(
      local.localId!,
      ownerUserUuid: _seller.uuid,
    ))!;
    expect(await queueSize(other), 0);
    expect(order.syncStatus, SyncStatus.rejected);
    expect(order.conflictReason, 'Transição não permitida');
    expect(order.serverSnapshot, isNull);
    expect(order.editableStatus, OrderStatus.draft);
    expect(await queueSize(local.localId!), 1);
    expect(controller.state.lastError, 'Transição não permitida');

    // "Usar a do servidor" descarta a fila do pedido.
    await repository.resolveUseServer(order, ownerUserUuid: _seller.uuid);
    final used = (await repository.findOrder(
      local.localId!,
      ownerUserUuid: _seller.uuid,
    ))!;
    expect(used.syncStatus, SyncStatus.synced);
    expect(used.status, OrderStatus.draft);
    expect(used.conflictReason, isNull);
    expect(await queueSize(local.localId!), 0);
  });

  test('create recusado: manter reenvia, usar a do servidor apaga', () async {
    final kept = await createOffline('customer-a');
    final discarded = await createOffline('customer-b');
    when(
      () => api.create(any()),
    ).thenThrow(const ApiException(status: 422, message: 'Cliente inválido'));

    final controller = await createController();
    await controller.syncNow();

    await repository.resolveKeepMine(
      (await repository.findOrder(kept, ownerUserUuid: _seller.uuid))!,
      ownerUserUuid: _seller.uuid,
    );
    final pending = (await repository.findOrder(
      kept,
      ownerUserUuid: _seller.uuid,
    ))!;
    expect(pending.syncStatus, SyncStatus.pending);
    expect(pending.conflictReason, isNull);
    expect(await queueSize(kept), 1);

    await repository.resolveUseServer(
      (await repository.findOrder(discarded, ownerUserUuid: _seller.uuid))!,
      ownerUserUuid: _seller.uuid,
    );
    expect(
      await repository.findOrder(discarded, ownerUserUuid: _seller.uuid),
      isNull,
    );
    expect(await queueSize(discarded), 0);
  });

  test('5xx só registra falha e o pedido segue pendente', () async {
    final localId = await createOffline('customer-a');
    when(() => api.create(any()))
        .thenThrow(const ApiException(status: 500, message: 'Erro interno'));

    final controller = await createController();
    await controller.syncNow();

    final entry = (await queueDao.peek(_seller.uuid))!;
    expect(entry[SyncQueueTable.orderLocalId], localId);
    expect(
      (await repository.findOrder(
        localId,
        ownerUserUuid: _seller.uuid,
      ))!.syncStatus,
      SyncStatus.pending,
    );
  });

  group('excluir rascunho', () {
    Future<int> syncedOrder() async {
      await ordersDao.upsertFromServer(
        ownerUserUuid: _seller.uuid,
        order: serverOrder(uuid: 'order-1', customerUuid: 'customer-a').toRow(),
      );
      return (await repository.fetchPage(
        ownerUserUuid: _seller.uuid,
        page: 1,
      )).single.localId!;
    }

    Future<List<Order>> visible() =>
        repository.fetchPage(ownerUserUuid: _seller.uuid, page: 1);

    test('criado offline apaga local e fila, sem chamada', () async {
      final localId = await createOffline('customer-a');

      await repository.delete(user: _seller, localId: localId);

      expect(
        await repository.findOrder(localId, ownerUserUuid: _seller.uuid),
        isNull,
      );
      expect(await queueSize(localId), 0);
      verifyZeroInteractions(api);
    });

    test('sincronizado some da lista, envia DELETE e 2xx apaga', () async {
      final localId = await syncedOrder();
      when(() => api.delete('order-1', 1)).thenAnswer((_) async {});

      await repository.delete(user: _seller, localId: localId);
      expect(await visible(), isEmpty);
      final entry = (await queueDao.peek(_seller.uuid))!;
      expect(entry[SyncQueueTable.operation], SyncOperation.delete.name);

      final controller = await createController();
      await controller.syncNow();

      verify(() => api.delete('order-1', 1)).called(1);
      expect(
        await repository.findOrder(localId, ownerUserUuid: _seller.uuid),
        isNull,
      );
      expect(await queueSize(localId), 0);
      expect(controller.state.lastError, isNull);
    });

    test('create em envio: DELETE sai depois dele, sem órfão', () async {
      final localId = await createOffline('customer-a');
      final posted = Completer<Order>();
      when(() => api.create(any())).thenAnswer((_) => posted.future);
      when(() => api.delete('order-1', 1)).thenAnswer((_) async {});

      final controller = await createController();
      final sync = controller.syncNow();
      await untilCalled(() => api.create(any()));
      // Mesmo OrdersDao do sync, como no app (provider único).
      await container
          .read(ordersRepositoryProvider)
          .delete(user: _seller, localId: localId);
      expect(await visible(), isEmpty);
      posted.complete(serverOrder(uuid: 'order-1', customerUuid: 'customer-a'));
      await sync;

      verify(() => api.delete('order-1', 1)).called(1);
      expect(
        await repository.findOrder(localId, ownerUserUuid: _seller.uuid),
        isNull,
      );
      expect(await queueSize(localId), 0);
    });

    test('edição na fila é trocada pelo DELETE', () async {
      final localId = await syncedOrder();
      final order = (await repository.findOrder(
        localId,
        ownerUserUuid: _seller.uuid,
      ))!;
      await repository.update(
        user: _seller,
        order: order.copyWith(notes: 'editado', items: [coffee]),
      );

      await repository.delete(user: _seller, localId: localId);

      expect(await queueSize(localId), 1);
      final entry = (await queueDao.peek(_seller.uuid))!;
      expect(entry[SyncQueueTable.operation], SyncOperation.delete.name);
    });

    test('409 de versão volta como conflito visível', () async {
      final localId = await syncedOrder();
      when(() => api.delete('order-1', 1)).thenThrow(
        const ApiException(status: 409, message: 'Versão desatualizada'),
      );
      when(() => api.get('order-1')).thenAnswer(
        (_) async => serverOrder(
          uuid: 'order-1',
          customerUuid: 'customer-a',
          version: 2,
        ),
      );
      await repository.delete(user: _seller, localId: localId);

      final controller = await createController();
      await controller.syncNow();

      final order = (await visible()).single;
      expect(order.syncStatus, SyncStatus.conflict);
      expect(order.serverSnapshot?.version, 2);
      expect(await queueSize(localId), 1);
    });

    test('404 = já excluído no servidor: apaga local', () async {
      final localId = await syncedOrder();
      when(
        () => api.delete('order-1', 1),
      ).thenThrow(const ApiException(status: 404, message: 'Não encontrado'));
      await repository.delete(user: _seller, localId: localId);

      final controller = await createController();
      await controller.syncNow();

      expect(
        await repository.findOrder(localId, ownerUserUuid: _seller.uuid),
        isNull,
      );
      expect(controller.state.lastError, isNull);
    });

    test('falha de rede mantém o DELETE na fila', () async {
      final localId = await syncedOrder();
      when(() => api.delete('order-1', 1))
          .thenThrow(const ApiException(status: null, message: 'Sem conexão'));
      await repository.delete(user: _seller, localId: localId);

      final controller = await createController();
      await controller.syncNow();

      expect(await queueSize(localId), 1);
      expect(await visible(), isEmpty);
    });

    test('só rascunho pode ser excluído', () async {
      final localId = await syncedOrder();
      await repository.changeStatus(
        user: _seller,
        localId: localId,
        status: OrderStatus.sent,
      );

      expect(
        () => repository.delete(user: _seller, localId: localId),
        throwsA(isA<OrderRuleException>()),
      );
    });
  });

  group('enviar ao salvar', () {
    Order sentOrder({int version = 2}) => serverOrder(
      uuid: 'order-1',
      customerUuid: 'customer-a',
      version: version,
      status: OrderStatus.sent,
    );

    Future<int> createAndSend() => repository.create(
      user: _seller,
      customer: customer('customer-a'),
      items: [coffee],
      shouldSend: true,
    );

    test('offline: create → status com uuid/version do create', () async {
      final localId = await createAndSend();
      expect(
        (await repository.findOrder(
          localId,
          ownerUserUuid: _seller.uuid,
        ))!.status,
        OrderStatus.sent,
      );
      expect(await queueSize(localId), 2);

      final calls = <String>[];
      when(() => api.create(any())).thenAnswer((_) async {
        calls.add('create');
        return serverOrder(uuid: 'order-1', customerUuid: 'customer-a');
      });
      when(() => api.patchStatus(any(), any())).thenAnswer((_) async {
        calls.add('status');
        return sentOrder();
      });

      final controller = await createController();
      await controller.syncNow();

      expect(calls, ['create', 'status']);
      final payload =
          verify(() => api.patchStatus('order-1', captureAny())).captured.single
              as Map;
      expect(payload, {'status': 'sent', 'version': 1});
      final order = (await repository.findOrder(
        localId,
        ownerUserUuid: _seller.uuid,
      ))!;
      expect(order.status, OrderStatus.sent);
      expect(order.version, 2);
      expect(order.syncStatus, SyncStatus.synced);
      expect(await queueSize(localId), 0);
    });

    test('online: envia sem syncNow', () async {
      when(() => api.create(any())).thenAnswer(
        (_) async => serverOrder(uuid: 'order-1', customerUuid: 'customer-a'),
      );
      when(() => api.patchStatus(any(), any()))
          .thenAnswer((_) async => sentOrder());
      final controller = await createController();
      await controller.syncNow();

      final localId = await container
          .read(ordersRepositoryProvider)
          .create(
            user: _seller,
            customer: customer('customer-a'),
            items: [coffee],
            shouldSend: true,
          );
      await untilCalled(() => api.patchStatus(any(), any()));
      await pumpEventQueue();

      expect(await queueSize(localId), 0);
      expect(
        (await repository.findOrder(
          localId,
          ownerUserUuid: _seller.uuid,
        ))!.status,
        OrderStatus.sent,
      );
    });

    test('edição antes do envio vai no create e o status depois', () async {
      final localId = await createOffline('customer-a');
      final draft = (await repository.findOrder(
        localId,
        ownerUserUuid: _seller.uuid,
      ))!;
      await repository.update(
        user: _seller,
        order: draft.copyWith(notes: 'editado'),
        shouldSend: true,
      );
      expect(await queueSize(localId), 2);
      when(() => api.create(any())).thenAnswer(
        (_) async => serverOrder(uuid: 'order-1', customerUuid: 'customer-a'),
      );
      when(() => api.patchStatus(any(), any()))
          .thenAnswer((_) async => sentOrder());

      final controller = await createController();
      await controller.syncNow();

      final payload =
          verify(() => api.create(captureAny())).captured.single as Map;
      expect(payload['notes'], 'editado');
      verifyNever(() => api.update(any(), any()));
      verify(() => api.patchStatus('order-1', any())).called(1);
      expect(await queueSize(localId), 0);
    });

    test('editar pedido do servidor e enviar: PUT → PATCH', () async {
      await ordersDao.upsertFromServer(
        ownerUserUuid: _seller.uuid,
        order: serverOrder(uuid: 'order-1', customerUuid: 'customer-a').toRow(),
      );
      final local = (await repository.fetchPage(
        ownerUserUuid: _seller.uuid,
        page: 1,
      )).single;
      await repository.update(
        user: _seller,
        order: local.copyWith(items: const [coffee]),
        shouldSend: true,
      );
      final calls = <String>[];
      when(() => api.update('order-1', any())).thenAnswer((_) async {
        calls.add('update');
        return serverOrder(
          uuid: 'order-1',
          customerUuid: 'customer-a',
          version: 2,
        );
      });
      when(() => api.patchStatus('order-1', any())).thenAnswer((_) async {
        calls.add('status');
        return sentOrder(version: 3);
      });

      final controller = await createController();
      await controller.syncNow();

      expect(calls, ['update', 'status']);
      final payload =
          verify(() => api.patchStatus('order-1', captureAny())).captured.single
              as Map;
      expect(payload['version'], 2);
      final order = (await repository.findOrder(
        local.localId!,
        ownerUserUuid: _seller.uuid,
      ))!;
      expect(order.status, OrderStatus.sent);
      expect(order.syncStatus, SyncStatus.synced);
    });

    test(
      'conflito de versão no meio: status fica e reenvia ao manter',
      () async {
        final localId = await createAndSend();
        when(() => api.create(any())).thenAnswer(
          (_) async => serverOrder(uuid: 'order-1', customerUuid: 'customer-a'),
        );
        when(() => api.patchStatus('order-1', any()))
            .thenThrow(const ApiException(status: 409, message: 'Versão'));
        when(() => api.get('order-1')).thenAnswer(
          (_) async => serverOrder(
            uuid: 'order-1',
            customerUuid: 'customer-a',
            version: 5,
          ),
        );

        final controller = await createController();
        await controller.syncNow();

        var order = (await repository.findOrder(
          localId,
          ownerUserUuid: _seller.uuid,
        ))!;
        expect(order.syncStatus, SyncStatus.conflict);
        expect(order.status, OrderStatus.sent);
        expect(order.serverUuid, 'order-1');
        expect(await queueSize(localId), 1);

        await repository.resolveKeepMine(order, ownerUserUuid: _seller.uuid);
        when(() => api.patchStatus('order-1', any()))
            .thenAnswer((_) async => sentOrder(version: 6));
        await controller.syncNow();

        final payload =
            verify(() => api.patchStatus('order-1', captureAny())).captured.last
                as Map;
        expect(payload['version'], 5);
        order = (await repository.findOrder(
          localId,
          ownerUserUuid: _seller.uuid,
        ))!;
        expect(order.syncStatus, SyncStatus.synced);
        expect(order.status, OrderStatus.sent);
      },
    );

    test('create recusado após enviar volta a rascunho editável', () async {
      final localId = await createAndSend();
      when(
        () => api.create(any()),
      ).thenThrow(const ApiException(status: 422, message: 'Cliente inválido'));
      final controller = await createController();
      await controller.syncNow();

      final rejected = (await repository.findOrder(
        localId,
        ownerUserUuid: _seller.uuid,
      ))!;
      expect(rejected.isRejected, isTrue);
      expect(rejected.status, OrderStatus.sent);
      // Detalhe mostra Editar/Excluir pelo canEdit.
      expect(rejected.canEdit, isTrue);
      await repository.update(user: _seller, order: rejected);

      final fixed = (await repository.findOrder(
        localId,
        ownerUserUuid: _seller.uuid,
      ))!;
      expect(fixed.status, OrderStatus.draft);
      expect(fixed.syncStatus, SyncStatus.pending);
      expect(await queueSize(localId), 1);
    });
  });

  group('troca de usuário', () {
    void switchTo(User user) =>
        (container.read(sessionControllerProvider.notifier) as _SignedInSession)
            .switchTo(user);

    String customerOf(Invocation invocation) =>
        (invocation.positionalArguments.first as Map)['customer_uuid']
            as String;

    test('no meio do envio para a fila do anterior', () async {
      final first = await createOffline('customer-a');
      final second = await createOffline('customer-b');
      when(() => api.create(any())).thenAnswer((invocation) async {
        switchTo(_otherSeller);
        final customerUuid = customerOf(invocation);
        return serverOrder(
          uuid: 'server-$customerUuid',
          customerUuid: customerUuid,
        );
      });
      final controller = await createController();
      await controller.syncNow();

      verify(() => api.create(any())).called(1);
      expect(await queueSize(first), 0);
      expect(await queueSize(second), 1);
    });

    test(
      'syncNow do novo usuário não reaproveita o envio do anterior',
      () async {
        await createOffline('customer-a');
        await createOffline('customer-c');
        await repository.create(
          user: _otherSeller,
          customer: customer('customer-b'),
          items: [coffee],
        );
        final release = Completer<void>();
        final sent = <String>[];
        when(() => api.create(any())).thenAnswer((invocation) async {
          final customerUuid = customerOf(invocation);
          sent.add(customerUuid);
          if (customerUuid == 'customer-a') await release.future;
          return serverOrder(
            uuid: 'server-$customerUuid',
            customerUuid: customerUuid,
          );
        });
        final controller = await createController();
        final sellerRun = controller.syncNow();
        await pumpEventQueue();
        expect(sent, ['customer-a']);

        switchTo(_otherSeller);
        final otherRun = controller.syncNow();
        expect(identical(otherRun, sellerRun), isFalse);
        release.complete();
        await otherRun;

        // customer-c é do anterior: fica na fila até ele voltar.
        expect(sent, ['customer-a', 'customer-b']);
        expect(await queueDao.countPendingOrders(_seller.uuid), 1);
        expect(await queueDao.countPendingOrders(_otherSeller.uuid), 0);
      },
    );

    test('zera o erro do anterior e reconta a fila do novo', () async {
      await createOffline('customer-a');
      for (final uuid in ['customer-b', 'customer-c']) {
        await repository.create(
          user: _otherSeller,
          customer: customer(uuid),
          items: [coffee],
        );
      }
      when(() => api.create(any()))
          .thenThrow(const ApiException(status: 500, message: 'Erro interno'));
      final controller = await createController();
      await controller.syncNow();
      expect(container.read(syncControllerProvider).lastError, isNotNull);
      expect(container.read(syncControllerProvider).pendingCount, 1);

      switchTo(_otherSeller);
      await pumpEventQueue();

      final state = container.read(syncControllerProvider);
      expect(state.lastError, isNull);
      expect(state.pendingCount, 2);
    });
  });
}
