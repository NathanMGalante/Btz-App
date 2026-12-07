import 'package:field_orders/shared/session/session_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/customers/customers_api.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/models/order_item.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/orders_api.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/models/product_unit.dart';
import 'package:field_orders/modules/products/products_api.dart';
import 'package:field_orders/modules/products/products_repository.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/modules/sync/sync_service.dart';
import 'package:field_orders/shared/models/api_response.dart';
import 'package:field_orders/shared/database/app_database.dart';
import 'package:field_orders/shared/database/catalog_sync_queue_dao.dart';
import 'package:field_orders/shared/database/customers_dao.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/orders_dao.dart';
import 'package:field_orders/shared/database/products_dao.dart';
import 'package:field_orders/shared/database/sync_queue_dao.dart';
import 'package:field_orders/shared/models/catalog_entity.dart';
import 'package:field_orders/shared/models/catalog_operation.dart';
import 'package:field_orders/shared/models/local_uuid.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:field_orders/shared/utils/api_field_names.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockOrdersApi extends Mock implements OrdersApi {}

class MockCustomersApi extends Mock implements CustomersApi {}

class MockProductsApi extends Mock implements ProductsApi {}

final _seller = User(
  uuid: 'user-1',
  name: 'Bia',
  email: 'bia@example.com',
  type: UserType.seller,
  createdAt: DateTime(2026, 12, 2),
);

class _SignedInSession extends SessionController {
  @override
  SessionState build() =>
      SessionState(status: SessionStatus.authenticated, user: _seller);
}

void main() {
  sqfliteFfiInit();

  late Database db;
  late CatalogSyncQueueDao catalogQueue;
  late SyncQueueDao ordersQueue;
  late MockOrdersApi ordersApi;
  late MockCustomersApi customersApi;
  late MockProductsApi productsApi;
  late CustomersRepository customers;
  late ProductsRepository products;
  late OrdersRepository orders;
  late SyncService service;

  /// Chamadas ao servidor, na ordem.
  late List<String> calls;

  Customer newCustomer(String name) => Customer(
    uuid: '',
    name: name,
    document: '11.222.333/0001-81',
    city: 'São Paulo',
    state: 'SP',
    createdAt: DateTime.utc(2026, 12, 3),
  );

  Product newProduct(String sku) => Product(
    uuid: '',
    sku: sku,
    name: 'Produto $sku',
    unit: ProductUnit.un,
    price: 10,
    isActive: true,
    createdAt: DateTime.utc(2026, 12, 3),
  );

  /// Servidor devolve o que recebeu com o uuid [uuid].
  void customerCreatedAs(String uuid) {
    when(() => customersApi.create(any())).thenAnswer((invocation) async {
      final payload = invocation.positionalArguments.first as Map;
      calls.add('POST customer ${payload['name']}');
      return newCustomer(payload['name'] as String).copyWithUuid(uuid);
    });
  }

  void productCreatedAs(String uuid) {
    when(() => productsApi.create(any())).thenAnswer((invocation) async {
      final payload = invocation.positionalArguments.first as Map;
      calls.add('POST product ${payload['sku']}');
      return Product(
        uuid: uuid,
        sku: payload['sku'] as String,
        name: payload['name'] as String,
        unit: ProductUnit.un,
        price: 10,
        isActive: true,
        createdAt: DateTime.utc(2026, 12, 3),
      );
    });
  }

  Future<int> orderFor(String customerUuid, String productUuid) async =>
      orders.create(
        user: _seller,
        customer: (await customers.findByUuid(customerUuid))!,
        items: [
          OrderItem(
            productUuid: productUuid,
            productName: 'Produto',
            quantity: 1,
            unitPrice: 10,
            position: 1,
          ),
        ],
      );

  Future<void> runSync({String owner = 'user-1'}) =>
      service.run(owner, canContinue: () => true);

  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    catalogQueue = CatalogSyncQueueDao(db);
    ordersQueue = SyncQueueDao(db);
    ordersApi = MockOrdersApi();
    customersApi = MockCustomersApi();
    productsApi = MockProductsApi();
    final customersDao = CustomersDao(db);
    final productsDao = ProductsDao(db);
    customers = CustomersRepository(customersDao, customersApi);
    products = ProductsRepository(productsDao, productsApi);
    orders = OrdersRepository(OrdersDao(db), ordersApi);
    service = SyncService(
      OrdersDao(db),
      ordersQueue,
      ordersApi,
      catalogQueue,
      customersDao,
      productsDao,
      customersApi,
      productsApi,
    );
    calls = [];
  });
  tearDown(() => db.close());

  test('catálogo vai antes dos pedidos e o uuid local é trocado', () async {
    final customerUuid = await customers.create(
      newCustomer('Mercado A'),
      ownerUserUuid: 'user-1',
    );
    final productUuid = await products.create(
      newProduct('SKU-1'),
      ownerUserUuid: 'user-1',
    );
    final localId = await orderFor(customerUuid, productUuid);
    customerCreatedAs('customer-server');
    productCreatedAs('product-server');
    final sentItems = <Object?>[];
    when(() => ordersApi.create(any())).thenAnswer((invocation) async {
      final payload = invocation.positionalArguments.first as Map;
      calls.add('POST order ${payload['customer_uuid']}');
      sentItems.add(payload['items']);
      return Order(
        serverUuid: 'order-server',
        status: OrderStatus.draft,
        customerUuid: payload['customer_uuid'] as String,
        customerName: 'Mercado A',
        sellerUuid: _seller.uuid,
        sellerName: _seller.name,
        total: 10,
        version: 1,
        createdAt: DateTime.utc(2026, 12, 3),
        updatedAt: DateTime.utc(2026, 12, 3),
      );
    });

    await runSync();

    expect(calls, [
      'POST customer Mercado A',
      'POST product SKU-1',
      'POST order customer-server',
    ]);
    expect(sentItems.single, [
      {'product_uuid': 'product-server', 'quantity': 1},
    ]);
    final order = (await orders.findOrder(localId, ownerUserUuid: 'user-1'))!;
    expect(order.customerUuid, 'customer-server');
    expect(order.items.single.productUuid, 'product-server');
    expect(order.syncStatus, SyncStatus.synced);
    final customer = (await customers.findByUuid('customer-server'))!;
    expect(customer.syncStatus, SyncStatus.synced);
    expect(await customers.findByUuid(customerUuid), isNull);
    expect(await catalogQueue.countPending('user-1'), 0);
  });

  /// Servidor aceita o pedido; guarda o payload enviado.
  List<Map<dynamic, dynamic>> ordersSent() {
    final sent = <Map<dynamic, dynamic>>[];
    when(() => ordersApi.create(any())).thenAnswer((invocation) async {
      final payload = invocation.positionalArguments.first as Map;
      sent.add(payload);
      return Order(
        serverUuid: 'order-server',
        status: OrderStatus.draft,
        customerUuid: payload['customer_uuid'] as String,
        customerName: 'Mercado A',
        sellerUuid: _seller.uuid,
        sellerName: _seller.name,
        total: 10,
        version: 1,
        createdAt: DateTime.utc(2026, 12, 3),
        updatedAt: DateTime.utc(2026, 12, 3),
      );
    });
    return sent;
  }

  /// Servidor já tem [existing] com o CNPJ de [newCustomer].
  void documentTakenBy(Customer? existing) {
    when(() => customersApi.create(any())).thenThrow(
      const ApiException(status: 409, message: 'CNPJ já cadastrado.'),
    );
    when(() => customersApi.list(document: '11.222.333/0001-81')).thenAnswer(
      (_) async => ApiResponse(status: 200, message: 'ok', data: [?existing]),
    );
  }

  final existingCustomer = Customer(
    uuid: 'customer-existing',
    name: 'Mercado Antigo',
    document: '11.222.333/0001-81',
    city: 'Campinas',
    state: 'SP',
    createdAt: DateTime.utc(2026, 11, 1),
  );

  test('422: vira "Erro" e o pedido dele fica pendente', () async {
    const message = 'CNPJ inválido.';
    final customerUuid = await customers.create(
      newCustomer('Mercado A'),
      ownerUserUuid: 'user-1',
    );
    final localId = await orderFor(customerUuid, 'product-1');
    when(() => customersApi.create(any()))
        .thenThrow(const ApiException(status: 422, message: message));

    await expectLater(runSync(), throwsA(isA<ApiException>()));

    final customer = (await customers.findByUuid(customerUuid))!;
    expect(customer.syncStatus, SyncStatus.rejected);
    expect(customer.conflictReason, ApiFieldNames.translate(message));
    expect(customer.serverSnapshot, isNull);
    verifyNever(() => ordersApi.create(any()));
    final order = (await orders.findOrder(localId, ownerUserUuid: 'user-1'))!;
    expect(order.syncStatus, SyncStatus.pending);
    expect(order.conflictReason, isNull);
    expect(await ordersQueue.countByOrder(localId), 1);

    // Recusado é pulado: o próximo envio não repete o POST.
    clearInteractions(customersApi);
    await runSync();
    verifyNever(() => customersApi.create(any()));
  });

  test('409: conflito com o cliente do servidor que tem o CNPJ', () async {
    final customerUuid = await customers.create(
      newCustomer('Mercado A'),
      ownerUserUuid: 'user-1',
    );
    final localId = await orderFor(customerUuid, 'product-1');
    documentTakenBy(existingCustomer);

    await expectLater(runSync(), throwsA(isA<ApiException>()));

    final customer = (await customers.findByUuid(customerUuid))!;
    expect(customer.syncStatus, SyncStatus.conflict);
    expect(customer.serverSnapshot?.uuid, 'customer-existing');
    expect(customer.serverSnapshot?.name, 'Mercado Antigo');
    expect(
      (await orders.findOrder(localId, ownerUserUuid: 'user-1'))!.syncStatus,
      SyncStatus.pending,
    );
    verifyNever(() => ordersApi.create(any()));
  });

  test('409 sem o duplicado no servidor: vira "Erro"', () async {
    final customerUuid = await customers.create(
      newCustomer('Mercado A'),
      ownerUserUuid: 'user-1',
    );
    documentTakenBy(null);

    await expectLater(runSync(), throwsA(isA<ApiException>()));

    final customer = (await customers.findByUuid(customerUuid))!;
    expect(customer.syncStatus, SyncStatus.rejected);
  });

  test(
    '"usar o do servidor" no create: pedido passa ao existente e sai',
    () async {
      final customerUuid = await customers.create(
        newCustomer('Mercado A'),
        ownerUserUuid: 'user-1',
      );
      final localId = await orderFor(customerUuid, 'product-1');
      documentTakenBy(existingCustomer);
      await expectLater(runSync(), throwsA(isA<ApiException>()));

      await customers.useServerVersion(
        (await customers.findByUuid(customerUuid))!,
      );
      final sent = ordersSent();
      clearInteractions(customersApi);
      await runSync();

      verifyNever(() => customersApi.create(any()));
      expect(sent.single['customer_uuid'], 'customer-existing');
      expect(await customers.findByUuid(customerUuid), isNull);
      final existing = (await customers.findByUuid('customer-existing'))!;
      expect(existing.syncStatus, SyncStatus.synced);
      expect(existing.name, 'Mercado Antigo');
      final order = (await orders.findOrder(localId, ownerUserUuid: 'user-1'))!;
      expect(order.customerUuid, 'customer-existing');
      expect(order.syncStatus, SyncStatus.synced);
      expect(await catalogQueue.countPending('user-1'), 0);
    },
  );

  test('editar o conflito limpa o snapshot e reenvia', () async {
    final uuid = await customers.create(
      newCustomer('Mercado A'),
      ownerUserUuid: 'user-1',
    );
    documentTakenBy(existingCustomer);
    await expectLater(runSync(), throwsA(isA<ApiException>()));

    await customers.update(
      Customer(
        uuid: uuid,
        name: 'Mercado A',
        document: '11.444.777/0001-61',
        city: 'São Paulo',
        state: 'SP',
        createdAt: DateTime.utc(2026, 12, 3),
      ),
      ownerUserUuid: 'user-1',
    );
    final edited = (await customers.findByUuid(uuid))!;
    expect(edited.syncStatus, SyncStatus.pending);
    expect(edited.serverSnapshot, isNull);

    customerCreatedAs('customer-server');
    await runSync();

    expect(calls, ['POST customer Mercado A']);
  });

  test(
    '409 na edição: "usar o do servidor" restaura o meu do servidor',
    () async {
      await ProductsDao(db)
          .upsertAll([newProduct('SKU-1').copyWithUuid('product-1').toRow()]);
      await products.update(
        newProduct('SKU-2').copyWithUuid('product-1'),
        ownerUserUuid: 'user-1',
      );
      when(() => productsApi.update('product-1', any())).thenThrow(
        const ApiException(status: 409, message: 'SKU já cadastrado.'),
      );
      when(() => productsApi.list(search: 'sku-2')).thenAnswer(
        (_) async => ApiResponse(
          status: 200,
          message: 'ok',
          data: [
            newProduct('sku-2x').copyWithUuid('product-x'),
            newProduct('Sku-2').copyWithUuid('product-2'),
          ],
        ),
      );

      await expectLater(runSync(), throwsA(isA<ApiException>()));

      final conflicted = (await products.findByUuid('product-1'))!;
      expect(conflicted.syncStatus, SyncStatus.conflict);
      expect(conflicted.serverSnapshot?.uuid, 'product-2');

      when(
        () => productsApi.get('product-1'),
      ).thenAnswer((_) async => newProduct('SKU-1').copyWithUuid('product-1'));
      await products.useServerVersion(conflicted);

      final restored = (await products.findByUuid('product-1'))!;
      expect(restored.sku, 'SKU-1');
      expect(restored.syncStatus, SyncStatus.synced);
      expect(restored.serverSnapshot, isNull);
      expect(await catalogQueue.has('product-1'), isFalse);
    },
  );

  test('editar o recusado limpa a recusa e reenvia o corrigido', () async {
    final uuid = await customers.create(
      newCustomer('Mercado A'),
      ownerUserUuid: 'user-1',
    );
    when(() => customersApi.create(any()))
        .thenThrow(const ApiException(status: 422, message: 'CNPJ inválido.'));
    await expectLater(runSync(), throwsA(isA<ApiException>()));

    final rejected = (await customers.findByUuid(uuid))!;
    await customers.update(
      Customer(
        uuid: uuid,
        name: 'Mercado Corrigido',
        document: '11.444.777/0001-61',
        city: 'São Paulo',
        state: 'SP',
        createdAt: rejected.createdAt,
      ),
      ownerUserUuid: 'user-1',
    );
    final edited = (await customers.findByUuid(uuid))!;
    expect(edited.syncStatus, SyncStatus.pending);
    expect(edited.conflictReason, isNull);

    customerCreatedAs('customer-server');
    await runSync();

    expect(calls, ['POST customer Mercado Corrigido']);
    expect(
      (await customers.findByUuid('customer-server'))!.syncStatus,
      SyncStatus.synced,
    );
  });

  test('cliente recusado corrigido: pedido pendente é enviado', () async {
    final uuid = await customers.create(
      newCustomer('Mercado A'),
      ownerUserUuid: 'user-1',
    );
    final localId = await orderFor(uuid, 'product-1');
    when(() => customersApi.create(any()))
        .thenThrow(const ApiException(status: 422, message: 'CNPJ inválido.'));
    await expectLater(runSync(), throwsA(isA<ApiException>()));
    expect(
      (await orders.findOrder(localId, ownerUserUuid: 'user-1'))!.syncStatus,
      SyncStatus.pending,
    );

    await customers.update(
      newCustomer('Mercado Corrigido').copyWithUuid(uuid),
      ownerUserUuid: 'user-1',
    );
    customerCreatedAs('customer-server');
    final sent = ordersSent();
    await runSync();

    expect(sent.single['customer_uuid'], 'customer-server');
    final order = (await orders.findOrder(localId, ownerUserUuid: 'user-1'))!;
    expect(order.syncStatus, SyncStatus.synced);
    expect(order.conflictReason, isNull);
  });

  test('produto recusado corrigido: pedido pendente é enviado', () async {
    await CustomersDao(
      db,
    ).upsertAll([newCustomer('Mercado A').copyWithUuid('customer-1').toMap()]);
    final uuid = await products.create(
      newProduct('SKU-1'),
      ownerUserUuid: 'user-1',
    );
    final localId = await orderFor('customer-1', uuid);
    when(() => productsApi.create(any()))
        .thenThrow(const ApiException(status: 422, message: 'SKU inválido.'));
    await expectLater(runSync(), throwsA(isA<ApiException>()));
    final rejected = (await orders.findOrder(
      localId,
      ownerUserUuid: 'user-1',
    ))!;
    expect(rejected.syncStatus, SyncStatus.pending);
    expect(rejected.conflictReason, isNull);

    await products.update(
      newProduct('SKU-2').copyWithUuid(uuid),
      ownerUserUuid: 'user-1',
    );
    productCreatedAs('product-server');
    final sent = ordersSent();
    await runSync();

    expect(sent.single['items'], [
      {'product_uuid': 'product-server', 'quantity': 1},
    ]);
    final order = (await orders.findOrder(localId, ownerUserUuid: 'user-1'))!;
    expect(order.syncStatus, SyncStatus.synced);
  });

  test('edição de item do servidor vai como PUT', () async {
    await CustomersDao(
      db,
    ).upsertAll([newCustomer('Mercado A').copyWithUuid('customer-1').toMap()]);
    await customers.update(
      newCustomer('Mercado B').copyWithUuid('customer-1'),
      ownerUserUuid: 'user-1',
    );
    when(() => customersApi.update('customer-1', any())).thenAnswer(
      (_) async => newCustomer('Mercado B').copyWithUuid('customer-1'),
    );

    await runSync();

    verify(() => customersApi.update('customer-1', any())).called(1);
    final customer = (await customers.findByUuid('customer-1'))!;
    expect(customer.name, 'Mercado B');
    expect(customer.syncStatus, SyncStatus.synced);
  });

  test('PUT com 404: recusado "não existe mais", sem repetir', () async {
    await ProductsDao(db)
        .upsertAll([newProduct('SKU-1').copyWithUuid('product-1').toRow()]);
    await products.update(
      newProduct('SKU-1').copyWithUuid('product-1'),
      ownerUserUuid: 'user-1',
    );
    when(() => productsApi.update('product-1', any()))
        .thenThrow(const ApiException(status: 404, message: 'Não encontrado.'));

    await expectLater(runSync(), throwsA(isA<ApiException>()));

    final product = (await products.findByUuid('product-1'))!;
    expect(product.syncStatus, SyncStatus.rejected);
    expect(product.conflictReason, SyncService.goneMessage);
    clearInteractions(productsApi);
    await runSync();
    verifyNever(() => productsApi.update(any(), any()));
  });

  test('PUT com 404 em uuid local: não marca "não existe mais"', () async {
    const uuid = '${LocalUuid.prefix}abc';
    await ProductsDao(db)
        .upsertAll([newProduct('SKU-1').copyWithUuid(uuid).toRow()]);
    await catalogQueue.enqueue(
      ownerUserUuid: 'user-1',
      entity: CatalogEntity.product,
      entityUuid: uuid,
      operation: CatalogOperation.update,
      payload: const {},
    );
    when(() => productsApi.update(uuid, any()))
        .thenThrow(const ApiException(status: 404, message: 'Não encontrado.'));

    await expectLater(runSync(), throwsA(isA<ApiException>()));

    final product = (await products.findByUuid(uuid))!;
    expect(product.conflictReason, isNull);
    expect(await catalogQueue.has(uuid), isTrue);
  });

  test('pedido recusado (422) vira "Erro" sem snapshot', () async {
    await CustomersDao(
      db,
    ).upsertAll([newCustomer('Mercado A').copyWithUuid('customer-1').toMap()]);
    final localId = await orderFor('customer-1', 'product-1');
    ordersSent();
    await runSync();
    final synced = (await orders.findOrder(localId, ownerUserUuid: 'user-1'))!;
    await orders.update(
      user: _seller,
      order: synced.copyWith(notes: 'Nova'),
    );
    when(() => ordersApi.update('order-server', any()))
        .thenThrow(const ApiException(status: 422, message: 'Inválido.'));

    await expectLater(
      runSync(),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 422)),
    );

    verifyNever(() => ordersApi.get(any()));
    final order = (await orders.findOrder(localId, ownerUserUuid: 'user-1'))!;
    expect(order.syncStatus, SyncStatus.rejected);
    expect(order.conflictReason, 'Inválido.');
    expect(order.serverSnapshot, isNull);
  });

  test('observação com "local-" não trava o pedido', () async {
    await CustomersDao(
      db,
    ).upsertAll([newCustomer('Mercado A').copyWithUuid('customer-1').toMap()]);
    await orders.create(
      user: _seller,
      customer: (await customers.findByUuid('customer-1'))!,
      notes: 'Entregar no local-2',
      items: const [
        OrderItem(
          productUuid: 'product-1',
          productName: 'Produto',
          quantity: 1,
          unitPrice: 10,
          position: 1,
        ),
      ],
    );
    when(() => ordersApi.create(any())).thenAnswer(
      (_) async => Order(
        serverUuid: 'order-server',
        status: OrderStatus.draft,
        customerUuid: 'customer-1',
        customerName: 'Mercado A',
        sellerUuid: _seller.uuid,
        sellerName: _seller.name,
        total: 10,
        version: 1,
        createdAt: DateTime.utc(2026, 12, 3),
        updatedAt: DateTime.utc(2026, 12, 3),
      ),
    );

    await runSync();

    verify(() => ordersApi.create(any())).called(1);
  });

  test('produto local excluído: pedido vira "Erro" com o motivo', () async {
    await CustomersDao(
      db,
    ).upsertAll([newCustomer('Mercado A').copyWithUuid('customer-1').toMap()]);
    final productUuid = await products.create(
      newProduct('SKU-1'),
      ownerUserUuid: 'user-1',
    );
    final localId = await orderFor('customer-1', productUuid);
    await products.delete(productUuid, ownerUserUuid: 'user-1');

    await runSync();

    verifyNever(() => ordersApi.create(any()));
    final order = (await orders.findOrder(localId, ownerUserUuid: 'user-1'))!;
    expect(order.syncStatus, SyncStatus.rejected);
    expect(order.conflictReason, SyncService.productGoneMessage);
  });

  test('DELETE com 404 = já excluído: some local e da fila', () async {
    await ProductsDao(db)
        .upsertAll([newProduct('SKU-1').copyWithUuid('product-1').toRow()]);
    await products.delete('product-1', ownerUserUuid: 'user-1');
    when(() => productsApi.delete('product-1'))
        .thenThrow(const ApiException(status: 404, message: 'Não encontrado.'));

    await runSync();

    expect(await products.findByUuids({'product-1'}), isEmpty);
    expect(await catalogQueue.has('product-1'), isFalse);
  });

  test('rede caiu no meio: o confirmado sai e o resto fica na fila', () async {
    await customers.create(newCustomer('Mercado A'), ownerUserUuid: 'user-1');
    final second = await customers.create(
      newCustomer('Mercado B'),
      ownerUserUuid: 'user-1',
    );
    await orderFor(second, 'product-1');
    var count = 0;
    when(() => customersApi.create(any())).thenAnswer((invocation) async {
      if (++count == 2) {
        throw const ApiException(status: null, message: 'Sem conexão.');
      }
      return newCustomer('Mercado A').copyWithUuid('customer-server');
    });

    await expectLater(
      runSync(),
      throwsA(
        isA<ApiException>().having((e) => e.isNetworkError, 'rede', true),
      ),
    );

    expect(await catalogQueue.countPending('user-1'), 1);
    expect(await catalogQueue.has(second), isTrue);
    expect(
      (await customers.findByUuid(second))!.syncStatus,
      SyncStatus.pending,
    );
    verifyNever(() => ordersApi.create(any()));
  });

  test('envia só a fila do dono', () async {
    await customers.create(newCustomer('Mercado B'), ownerUserUuid: 'user-2');

    await runSync();

    verifyNever(() => customersApi.create(any()));
    expect(await catalogQueue.countPending('user-2'), 1);
    expect(await catalogQueue.countPending('user-1'), 0);
  });

  test('pendentes da barra somam pedidos e catálogo', () async {
    final customerUuid = await customers.create(
      newCustomer('Mercado A'),
      ownerUserUuid: 'user-1',
    );
    await products.create(newProduct('SKU-1'), ownerUserUuid: 'user-1');
    await orderFor(customerUuid, 'product-1');
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        ordersApiProvider.overrideWithValue(ordersApi),
        customersApiProvider.overrideWithValue(customersApi),
        productsApiProvider.overrideWithValue(productsApi),
        isOnlineProvider.overrideWith((ref) => Stream.value(false)),
        sessionControllerProvider.overrideWith(_SignedInSession.new),
      ],
    );
    addTearDown(container.dispose);
    container.listen(syncControllerProvider, (_, _) {});

    await container.read(syncControllerProvider.notifier).refreshPendingCount();

    expect(container.read(syncControllerProvider).pendingCount, 3);
  });
}

extension on Customer {
  Customer copyWithUuid(String uuid) => Customer(
    uuid: uuid,
    name: name,
    document: document,
    city: city,
    state: state,
    phone: phone,
    createdAt: createdAt,
  );
}

extension on Product {
  Product copyWithUuid(String uuid) => Product(
    uuid: uuid,
    sku: sku,
    name: name,
    unit: unit,
    price: price,
    isActive: isActive,
    createdAt: createdAt,
  );
}
