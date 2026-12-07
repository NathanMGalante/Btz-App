import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/models/order_filter.dart';
import 'package:field_orders/modules/orders/models/order_item.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_rule_exception.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/orders_api.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/shared/database/app_database.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/database/orders_dao.dart';
import 'package:field_orders/shared/database/sync_queue_dao.dart';
import 'package:field_orders/shared/models/api_response.dart';
import 'package:field_orders/shared/models/local_uuid.dart';
import 'package:field_orders/shared/models/page_meta.dart';
import 'package:field_orders/shared/models/sync_operation.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockOrdersApi extends Mock implements OrdersApi {}

void main() {
  sqfliteFfiInit();

  final seller = User(
    uuid: 'user-1',
    name: 'Bia',
    email: 'bia@example.com',
    type: UserType.seller,
    createdAt: DateTime(2026, 12, 2),
  );
  final customer = Customer(
    uuid: 'customer-1',
    name: 'Mercado Bom Preço Ltda',
    document: '11.222.333/0001-81',
    createdAt: DateTime(2026, 12, 3),
  );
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

  Order serverOrder({
    String notes = 'do servidor',
    int version = 1,
    String uuid = 'order-1',
    String createdAt = '2026-12-03T14:30:00-03:00',
  }) => Order(
    serverUuid: uuid,
    status: OrderStatus.draft,
    customerUuid: customer.uuid,
    customerName: customer.name,
    sellerUuid: seller.uuid,
    sellerName: seller.name,
    notes: notes,
    total: 37.80,
    version: version,
    createdAt: DateTime.parse(createdAt),
    updatedAt: DateTime.parse(createdAt),
  );

  void givenServerPage(List<Order> orders) {
    when(() => api.list(page: any(named: 'page'))).thenAnswer(
      (_) async => ApiResponse(
        status: 200,
        message: 'ok',
        data: orders,
        meta: const PageMeta(
          currentPage: 1,
          perPage: 15,
          total: 1,
          lastPage: 1,
        ),
      ),
    );
  }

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

  test(
    'criar offline grava pendente, sem uuid, e enfileira o create',
    () async {
      final localId = await repository.create(
        user: seller,
        customer: customer,
        notes: 'Entregar pela manhã',
        items: [coffee],
      );

      final order = (await repository.findOrder(
        localId,
        ownerUserUuid: seller.uuid,
      ))!;
      expect(order.syncStatus, SyncStatus.pending);
      expect(order.isCreatedOffline, isTrue);
      expect(order.total, 37.8);
      expect(order.items.single.productUuid, coffee.productUuid);

      final entry = (await queueDao.peek(seller.uuid))!;
      expect(entry[SyncQueueTable.operation], SyncOperation.create.name);
      expect(entry[SyncQueueTable.payload], {
        'customer_uuid': customer.uuid,
        'notes': 'Entregar pela manhã',
        'items': [
          {'product_uuid': coffee.productUuid, 'quantity': coffee.quantity},
        ],
      });
      verifyZeroInteractions(api);
    },
  );

  test('chips filtram no banco: Pendente = pending/conflict, '
      'Enviado e Faturado só sincronizados', () async {
    givenServerPage([
      serverOrder(uuid: 'sent').copyWith(status: OrderStatus.sent),
      serverOrder(uuid: 'invoiced').copyWith(status: OrderStatus.invoiced),
      serverOrder(uuid: 'changed'),
      serverOrder(uuid: 'conflict'),
    ]);
    await repository.refresh(
      canContinue: () => true,
      ownerUserUuid: seller.uuid,
      page: 1,
    );
    await repository.create(user: seller, customer: customer, items: [coffee]);
    final all = await repository.fetchPage(ownerUserUuid: seller.uuid, page: 1);
    int idOf(String uuid) =>
        all.firstWhere((o) => o.serverUuid == uuid).localId!;
    // Enviado local ainda não sincronizado: fica fora de Enviado, entra em Pendente.
    await repository.changeStatus(
      user: seller,
      localId: idOf('changed'),
      status: OrderStatus.sent,
    );
    await ordersDao.markConflict(
      idOf('conflict'),
      null,
      ownerUserUuid: seller.uuid,
    );

    Future<Set<String?>> page(OrderFilter? filter) async => {
      for (final order in await repository.fetchPage(
        ownerUserUuid: seller.uuid,
        page: 1,
        status: filter,
      ))
        order.serverUuid,
    };

    expect(await page(null), {'sent', 'invoiced', 'changed', 'conflict', null});
    expect(await page(OrderFilter.draft), {'conflict', null});
    expect(await page(OrderFilter.pending), {'changed', 'conflict', null});
    expect(await page(OrderFilter.sent), {'sent'});
    expect(await page(OrderFilter.invoiced), {'invoiced'});
  });

  test('pedidos do cliente: servidor filtrado + pendentes locais', () async {
    when(() => api.list(page: 1, customerUuid: customer.uuid)).thenAnswer(
      (_) async =>
          ApiResponse(status: 200, message: 'ok', data: [serverOrder()]),
    );
    await repository.refresh(
      canContinue: () => true,
      ownerUserUuid: seller.uuid,
      page: 1,
      customerUuid: customer.uuid,
    );
    await repository.create(user: seller, customer: customer, items: [coffee]);
    await repository.create(
      user: seller,
      customer: Customer(
        uuid: 'customer-2',
        name: 'Padaria Sol',
        document: '11222333000262',
        createdAt: DateTime(2026, 12, 3),
      ),
      items: [coffee],
    );

    final orders = await repository.fetchPage(
      ownerUserUuid: seller.uuid,
      page: 1,
      customerUuid: customer.uuid,
    );

    expect(orders, hasLength(2));
    expect(orders.map((o) => o.customerUuid).toSet(), {customer.uuid});
    expect(
      orders.where((o) => o.syncStatus == SyncStatus.pending),
      hasLength(1),
    );
    verify(() => api.list(page: 1, customerUuid: customer.uuid)).called(1);
  });

  test(
    'cliente local: refresh não chama a API e a lista vem do SQLite',
    () async {
      final localCustomer = Customer(
        uuid: '${LocalUuid.prefix}abc',
        name: 'Mercado Novo',
        document: '11222333000262',
        createdAt: DateTime(2026, 12, 3),
      );
      await repository.create(
        user: seller,
        customer: localCustomer,
        items: [coffee],
      );

      final hasNextPage = await repository.refresh(
        canContinue: () => true,
        ownerUserUuid: seller.uuid,
        page: 1,
        customerUuid: localCustomer.uuid,
      );
      final orders = await repository.fetchPage(
        ownerUserUuid: seller.uuid,
        page: 1,
        customerUuid: localCustomer.uuid,
      );

      expect(hasNextPage, isFalse);
      expect(orders, hasLength(1));
      verifyNever(
        () => api.list(
          page: any(named: 'page'),
          customerUuid: any(named: 'customerUuid'),
        ),
      );
    },
  );

  test('refresh do servidor não pisa pedido pendente', () async {
    givenServerPage([serverOrder()]);
    await repository.refresh(
      canContinue: () => true,
      ownerUserUuid: seller.uuid,
      page: 1,
    );
    final synced = (await repository.fetchPage(
      ownerUserUuid: seller.uuid,
      page: 1,
    )).single;
    expect(synced.syncStatus, SyncStatus.synced);

    await repository.update(
      user: seller,
      order: synced.copyWith(notes: 'editado offline', items: [coffee]),
    );
    givenServerPage([serverOrder(notes: 'mudou no servidor', version: 2)]);
    await repository.refresh(
      canContinue: () => true,
      ownerUserUuid: seller.uuid,
      page: 1,
    );

    final order = (await repository.findOrder(
      synced.localId!,
      ownerUserUuid: seller.uuid,
    ))!;
    expect(order.syncStatus, SyncStatus.pending);
    expect(order.notes, 'editado offline');
    expect(order.version, 1);
  });

  test('editar com observação apagada limpa a observação salva', () async {
    givenServerPage([serverOrder()]);
    await repository.refresh(
      canContinue: () => true,
      ownerUserUuid: seller.uuid,
      page: 1,
    );
    final synced = (await repository.fetchPage(
      ownerUserUuid: seller.uuid,
      page: 1,
    )).single;
    await repository.update(
      user: seller,
      order: synced.copyWith(notes: 'entregar cedo', items: [coffee]),
    );

    await repository.update(
      user: seller,
      order: synced.copyWith(shouldClearNotes: true, items: [coffee]),
    );

    expect(
      (await repository.findOrder(
        synced.localId!,
        ownerUserUuid: seller.uuid,
      ))!.notes,
      isNull,
    );
  });

  test('usar a do servidor descarta a edição local e a fila', () async {
    givenServerPage([serverOrder()]);
    await repository.refresh(
      canContinue: () => true,
      ownerUserUuid: seller.uuid,
      page: 1,
    );
    final synced = (await repository.fetchPage(
      ownerUserUuid: seller.uuid,
      page: 1,
    )).single;
    await repository.update(
      user: seller,
      order: synced.copyWith(notes: 'editado offline', items: [coffee]),
    );
    await ordersDao.markConflict(
      synced.localId!,
      serverOrder(notes: 'mudou no servidor', version: 2).toMap(),
      ownerUserUuid: seller.uuid,
    );

    final conflict = (await repository.findOrder(
      synced.localId!,
      ownerUserUuid: seller.uuid,
    ))!;
    await repository.resolveUseServer(conflict, ownerUserUuid: seller.uuid);

    final order = (await repository.findOrder(
      synced.localId!,
      ownerUserUuid: seller.uuid,
    ))!;
    expect(order.syncStatus, SyncStatus.synced);
    expect(order.notes, 'mudou no servidor');
    expect(order.version, 2);
    expect(order.serverSnapshot, isNull);
    expect(await queueDao.countByOrder(synced.localId!), 0);
  });

  test(
    'editar pedido recusado troca o envio na fila e volta a pendente',
    () async {
      givenServerPage([serverOrder()]);
      await repository.refresh(
        canContinue: () => true,
        ownerUserUuid: seller.uuid,
        page: 1,
      );
      final synced = (await repository.fetchPage(
        ownerUserUuid: seller.uuid,
        page: 1,
      )).single;
      await repository.update(
        user: seller,
        order: synced.copyWith(notes: 'produto inativo', items: [coffee]),
      );
      await ordersDao.markConflict(
        synced.localId!,
        null,
        reason: 'Produto inativo.',
        ownerUserUuid: seller.uuid,
      );
      final rejected = (await repository.findOrder(
        synced.localId!,
        ownerUserUuid: seller.uuid,
      ))!;
      expect(rejected.syncStatus, SyncStatus.rejected);
      expect(rejected.canEdit, isTrue);

      await repository.update(
        user: seller,
        order: rejected.copyWith(notes: 'corrigido', items: [coffee]),
      );

      final order = (await repository.findOrder(
        synced.localId!,
        ownerUserUuid: seller.uuid,
      ))!;
      expect(order.syncStatus, SyncStatus.pending);
      expect(order.conflictReason, isNull);
      expect(order.serverSnapshot, isNull);
      expect(await queueDao.countByOrder(synced.localId!), 1);
      final entry = (await queueDao.peek(seller.uuid))!;
      expect(entry[SyncQueueTable.operation], SyncOperation.update.name);
      expect((entry[SyncQueueTable.payload]! as Map)['notes'], 'corrigido');
    },
  );

  test('editar conflito de versão reenvia com a versão do servidor', () async {
    givenServerPage([serverOrder()]);
    await repository.refresh(
      canContinue: () => true,
      ownerUserUuid: seller.uuid,
      page: 1,
    );
    final synced = (await repository.fetchPage(
      ownerUserUuid: seller.uuid,
      page: 1,
    )).single;
    await repository.update(
      user: seller,
      order: synced.copyWith(notes: 'editado offline', items: [coffee]),
    );
    await ordersDao.markConflict(
      synced.localId!,
      serverOrder(notes: 'mudou no servidor', version: 3).toMap(),
      ownerUserUuid: seller.uuid,
    );
    final conflict = (await repository.findOrder(
      synced.localId!,
      ownerUserUuid: seller.uuid,
    ))!;
    expect(conflict.syncStatus, SyncStatus.conflict);
    expect(conflict.canEdit, isTrue);

    await repository.update(
      user: seller,
      order: conflict.copyWith(notes: 'juntei as duas', items: [coffee]),
    );

    final order = (await repository.findOrder(
      synced.localId!,
      ownerUserUuid: seller.uuid,
    ))!;
    expect(order.syncStatus, SyncStatus.pending);
    expect(order.version, 3);
    expect(order.serverSnapshot, isNull);
    expect(await queueDao.countByOrder(synced.localId!), 1);
    final entry = (await queueDao.peek(seller.uuid))!;
    expect(entry[SyncQueueTable.operation], SyncOperation.update.name);
    expect((entry[SyncQueueTable.payload]! as Map)['notes'], 'juntei as duas');
  });

  test('vendedor não fatura pedido enviado', () async {
    final localId = await repository.create(
      user: seller,
      customer: customer,
      items: [coffee],
    );
    await repository.changeStatus(
      user: seller,
      localId: localId,
      status: OrderStatus.sent,
    );

    await expectLater(
      repository.changeStatus(
        user: seller,
        localId: localId,
        status: OrderStatus.invoiced,
      ),
      throwsA(isA<OrderRuleException>()),
    );
    await expectLater(
      repository.update(
        user: seller,
        order: Order(
          localId: localId,
          status: OrderStatus.sent,
          customerUuid: customer.uuid,
          customerName: customer.name,
          total: 0.00,
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      ),
      throwsA(isA<OrderRuleException>()),
    );
  });

  group('status por perfil', () {
    final admin = User(
      uuid: 'admin-1',
      name: 'Ana',
      email: 'ana@example.com',
      type: UserType.admin,
      createdAt: DateTime(2026, 12, 2),
    );
    final otherSeller = User(
      uuid: 'user-2',
      name: 'Caio',
      email: 'caio@example.com',
      type: UserType.seller,
      createdAt: DateTime(2026, 12, 2),
    );

    // Cada usuário tem a própria cópia do pedido de [seller] vindo do servidor.
    Future<int> copyOf(User owner) async {
      await ordersDao.upsertFromServer(
        ownerUserUuid: owner.uuid,
        order: serverOrder().toRow(),
      );
      final refs = await ordersDao.fetchSyncedRefs(ownerUserUuid: owner.uuid);
      return refs.single[OrdersTable.localId]! as int;
    }

    test('destinos permitidos seguem a API', () {
      final draft = serverOrder();
      final sent = draft.copyWith(status: OrderStatus.sent);
      final invoiced = draft.copyWith(status: OrderStatus.invoiced);

      expect(draft.allowedStatusTargets(seller), [OrderStatus.sent]);
      expect(draft.allowedStatusTargets(admin), [OrderStatus.sent]);
      expect(draft.allowedStatusTargets(otherSeller), isEmpty);
      expect(sent.allowedStatusTargets(seller), isEmpty);
      expect(sent.allowedStatusTargets(admin), [OrderStatus.invoiced]);
      expect(invoiced.allowedStatusTargets(admin), isEmpty);
      // Sem draft → invoiced, nem para admin.
      expect(
        draft.statusChangeBlockReason(admin, OrderStatus.invoiced),
        Order.invalidTransitionMessage,
      );
    });

    test('criar e enviar grava sent e enfileira create + status', () async {
      final localId = await repository.create(
        user: seller,
        customer: customer,
        items: [coffee],
        shouldSend: true,
      );

      final order = (await repository.findOrder(
        localId,
        ownerUserUuid: seller.uuid,
      ))!;
      expect(order.status, OrderStatus.sent);
      expect(order.syncStatus, SyncStatus.pending);
      final first = (await queueDao.peek(seller.uuid))!;
      expect(first[SyncQueueTable.operation], SyncOperation.create.name);
      await queueDao.remove(first[SyncQueueTable.id]! as int);
      final second = (await queueDao.peek(seller.uuid))!;
      expect(second[SyncQueueTable.operation], SyncOperation.status.name);
      expect(second[SyncQueueTable.payload], {'status': 'sent'});
    });

    test('admin fatura pedido enviado; não fatura rascunho', () async {
      final localId = await copyOf(admin);
      await expectLater(
        repository.changeStatus(
          user: admin,
          localId: localId,
          status: OrderStatus.invoiced,
        ),
        throwsA(isA<OrderRuleException>()),
      );
      await repository.changeStatus(
        user: admin,
        localId: localId,
        status: OrderStatus.sent,
      );
      await repository.changeStatus(
        user: admin,
        localId: localId,
        status: OrderStatus.invoiced,
      );

      expect(
        (await repository.findOrder(
          localId,
          ownerUserUuid: admin.uuid,
        ))!.status,
        OrderStatus.invoiced,
      );
    });

    test('vendedor não envia pedido de outro', () async {
      final localId = await copyOf(otherSeller);
      await expectLater(
        repository.changeStatus(
          user: otherSeller,
          localId: localId,
          status: OrderStatus.sent,
        ),
        throwsA(
          isA<OrderRuleException>().having(
            (error) => error.message,
            'message',
            Order.onlyOwnerSendsMessage,
          ),
        ),
      );
      final order = (await repository.findOrder(
        localId,
        ownerUserUuid: otherSeller.uuid,
      ))!;
      await expectLater(
        repository.update(user: otherSeller, order: order, shouldSend: true),
        throwsA(isA<OrderRuleException>()),
      );
      expect(
        (await repository.findOrder(
          localId,
          ownerUserUuid: otherSeller.uuid,
        ))!.status,
        OrderStatus.draft,
      );
    });
  });

  test('refreshOrder não grava se o usuário saiu durante o GET', () async {
    givenServerPage([serverOrder()]);
    await repository.refresh(
      canContinue: () => true,
      ownerUserUuid: seller.uuid,
      page: 1,
    );
    final cached = (await repository.fetchPage(
      ownerUserUuid: seller.uuid,
      page: 1,
    )).single;
    when(() => api.get('order-1')).thenAnswer(
      (_) async => serverOrder(notes: 'mudou no servidor', version: 2),
    );

    await repository.refreshOrder(
      ownerUserUuid: seller.uuid,
      order: cached,
      canContinue: () => false,
    );

    expect(
      (await repository.findOrder(
        cached.localId!,
        ownerUserUuid: seller.uuid,
      ))!.notes,
      'do servidor',
    );
  });

  group('reconciliação do refresh', () {
    Future<List<Order>> cachedOrders() =>
        repository.fetchPage(ownerUserUuid: seller.uuid, page: 1);

    test('excluído aqui não volta com refresh concorrente', () async {
      givenServerPage([serverOrder()]);
      await repository.refresh(
        canContinue: () => true,
        ownerUserUuid: seller.uuid,
        page: 1,
      );
      final localId = (await cachedOrders()).single.localId!;

      // Lista pedida antes do DELETE e respondida depois dele.
      final slowList = Completer<ApiResponse<List<Order>>>();
      when(() => api.list(page: any(named: 'page')))
          .thenAnswer((_) => slowList.future);
      final refreshing = repository.refresh(
        canContinue: () => true,
        ownerUserUuid: seller.uuid,
        page: 1,
      );
      await repository.delete(user: seller, localId: localId);
      // Sync após o DELETE 2xx.
      await ordersDao.delete(localId, ownerUserUuid: seller.uuid);
      slowList.complete(
        ApiResponse(status: 200, message: 'ok', data: [serverOrder()]),
      );
      await refreshing;

      expect(await cachedOrders(), isEmpty);
      expect(
        await ordersDao.findByLocalId(localId, ownerUserUuid: seller.uuid),
        isNull,
      );
    });

    test('apagado no servidor por outro usuário some do cache', () async {
      givenServerPage([serverOrder()]);
      await repository.refresh(
        canContinue: () => true,
        ownerUserUuid: seller.uuid,
        page: 1,
      );
      expect(await cachedOrders(), hasLength(1));

      givenServerPage([]);
      await repository.refresh(
        canContinue: () => true,
        ownerUserUuid: seller.uuid,
        page: 1,
      );

      expect(await cachedOrders(), isEmpty);
    });

    test('pendentes e em conflito ficam', () async {
      givenServerPage([serverOrder()]);
      await repository.refresh(
        canContinue: () => true,
        ownerUserUuid: seller.uuid,
        page: 1,
      );
      final edited = (await repository.findOrder(
        (await cachedOrders()).single.localId!,
        ownerUserUuid: seller.uuid,
      ))!;
      await repository.update(
        user: seller,
        order: edited.copyWith(notes: 'editado offline'),
      );
      await repository.create(
        user: seller,
        customer: customer,
        items: [coffee],
      );
      final conflictId = await repository.create(
        user: seller,
        customer: customer,
        items: [coffee],
      );
      await ordersDao.markConflict(
        conflictId,
        null,
        reason: 'recusado',
        ownerUserUuid: seller.uuid,
      );

      givenServerPage([]);
      await repository.refresh(
        canContinue: () => true,
        ownerUserUuid: seller.uuid,
        page: 1,
      );

      expect(await cachedOrders(), hasLength(3));
    });

    test('fora do intervalo da página não é removido', () async {
      final older = serverOrder(
        uuid: 'order-0',
        createdAt: '2026-12-01T10:00:00-03:00',
      );
      givenServerPage([serverOrder(), older]);
      await repository.refresh(
        canContinue: () => true,
        ownerUserUuid: seller.uuid,
        page: 1,
      );

      // Página 1 de 2 só com o mais novo: o antigo está na página 2.
      when(() => api.list(page: any(named: 'page'))).thenAnswer(
        (_) async => ApiResponse(
          status: 200,
          message: 'ok',
          data: [serverOrder()],
          meta: const PageMeta(
            currentPage: 1,
            perPage: 1,
            total: 2,
            lastPage: 2,
          ),
        ),
      );
      await repository.refresh(
        canContinue: () => true,
        ownerUserUuid: seller.uuid,
        page: 1,
      );

      expect(await cachedOrders(), hasLength(2));
    });
  });
}
