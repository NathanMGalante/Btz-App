import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/customers/customers_api.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_item.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/orders_api.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/shared/database/app_database.dart';
import 'package:field_orders/shared/database/customers_dao.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/orders_dao.dart';
import 'package:field_orders/shared/database/sync_queue_dao.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:field_orders/shared/session/session_status.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockOrdersApi extends Mock implements OrdersApi {}

class MockCustomersApi extends Mock implements CustomersApi {}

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
  late MockCustomersApi customersApi;
  late OrdersRepository repository;

  Order serverOrder({
    required String uuid,
    required String customerUuid,
    int version = 1,
  }) => Order(
    serverUuid: uuid,
    status: OrderStatus.draft,
    customerUuid: customerUuid,
    customerName: 'Cliente $customerUuid',
    sellerUuid: _seller.uuid,
    sellerName: _seller.name,
    notes: 'do servidor',
    total: 37.80,
    version: version,
    createdAt: DateTime(2026, 12, 3),
    updatedAt: DateTime(2026, 12, 3),
    items: const [coffee],
  );

  Future<int> createOffline(String customerUuid) => repository.create(
    user: _seller,
    customer: Customer(
      uuid: customerUuid,
      name: 'Cliente $customerUuid',
      document: '11.222.333/0001-81',
      createdAt: DateTime(2026, 12, 3),
    ),
    items: [coffee],
  );

  Future<Order> find(int localId) async =>
      (await repository.findOrder(localId, ownerUserUuid: _seller.uuid))!;

  Future<void> syncNow() async {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        ordersApiProvider.overrideWithValue(api),
        customersApiProvider.overrideWithValue(customersApi),
        isOnlineProvider.overrideWith((ref) => Stream.value(true)),
        sessionControllerProvider.overrideWith(_SignedInSession.new),
      ],
    );
    addTearDown(container.dispose);
    container.listen(syncControllerProvider, (_, _) {});
    await container.read(isOnlineProvider.future);
    await container.read(syncControllerProvider.notifier).syncNow();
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
    customersApi = MockCustomersApi();
    repository = OrdersRepository(ordersDao, api);
  });
  tearDown(() => db.close());

  test(
    'should send the queue in order and remove each item after confirmation',
    () async {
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

      await syncNow();

      expect(sent, ['customer-a', 'customer-b']);
      expect(await queueDao.countByOrder(first), 0);
      expect(await queueDao.countByOrder(second), 0);
      expect((await find(first)).syncStatus, SyncStatus.synced);
    },
  );

  test('should keep the order in the queue when the network fails', () async {
    final localId = await createOffline('customer-a');
    when(() => api.create(any())).thenThrow(
      const ApiException(status: null, message: 'Sem conexão com o servidor.'),
    );

    await syncNow();

    expect(await queueDao.countByOrder(localId), 1);
    expect((await find(localId)).syncStatus, SyncStatus.pending);
  });

  Future<Order> givenConflict() async {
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
    when(() => api.get('order-1')).thenAnswer(
      (_) async =>
          serverOrder(uuid: 'order-1', customerUuid: 'customer-a', version: 2),
    );
    await syncNow();
    return find(local.localId!);
  }

  test(
    'should turn a version 409 into a conflict with the server version',
    () async {
      final order = await givenConflict();

      expect(order.syncStatus, SyncStatus.conflict);
      expect(order.serverSnapshot?.version, 2);
      expect(await queueDao.countByOrder(order.localId!), 1);
    },
  );

  test(
    'should resend the local change with the server version when keeping mine',
    () async {
      final conflict = await givenConflict();
      await repository.resolveKeepMine(conflict, ownerUserUuid: _seller.uuid);
      when(() => api.update('order-1', any())).thenAnswer(
        (_) async => serverOrder(
          uuid: 'order-1',
          customerUuid: 'customer-a',
          version: 3,
        ),
      );

      await syncNow();

      final payload =
          verify(() => api.update('order-1', captureAny())).captured.last
              as Map;
      expect(payload['version'], 2);
      expect(payload['notes'], 'editado offline');
      expect((await find(conflict.localId!)).syncStatus, SyncStatus.synced);
    },
  );

  test(
    'should discard the local change when using the server version',
    () async {
      final conflict = await givenConflict();

      await repository.resolveUseServer(conflict, ownerUserUuid: _seller.uuid);

      final order = await find(conflict.localId!);
      expect(order.syncStatus, SyncStatus.synced);
      expect(order.notes, 'do servidor');
      expect(order.version, 2);
      expect(await queueDao.countByOrder(conflict.localId!), 0);
    },
  );

  test(
    'should send the order with the server uuid for a customer created offline',
    () async {
      final customerUuid =
          await CustomersRepository(CustomersDao(db), customersApi).create(
            Customer(
              uuid: '',
              name: 'Mercado Novo',
              document: '11.222.333/0001-81',
              createdAt: DateTime(2026, 12, 3),
            ),
            ownerUserUuid: _seller.uuid,
          );
      final localId = await createOffline(customerUuid);
      when(() => customersApi.create(any())).thenAnswer(
        (_) async => Customer(
          uuid: 'customer-server',
          name: 'Mercado Novo',
          document: '11.222.333/0001-81',
          createdAt: DateTime(2026, 12, 3),
        ),
      );
      when(() => api.create(any())).thenAnswer(
        (_) async =>
            serverOrder(uuid: 'order-1', customerUuid: 'customer-server'),
      );

      await syncNow();

      final payload =
          verify(() => api.create(captureAny())).captured.single as Map;
      expect(customerUuid, startsWith('local-'));
      expect(payload['customer_uuid'], 'customer-server');
      expect((await find(localId)).syncStatus, SyncStatus.synced);
    },
  );

  test(
    'should send the new payload of an item created offline by another user',
    () async {
      final customers = CustomersRepository(CustomersDao(db), customersApi);
      Customer named(String uuid, String name) => Customer(
        uuid: uuid,
        name: name,
        document: '11.222.333/0001-81',
        createdAt: DateTime(2026, 12, 3),
      );
      final uuid = await customers.create(
        named('', 'Mercado Antigo'),
        ownerUserUuid: 'user-2',
      );
      await customers.update(
        named(uuid, 'Mercado Novo'),
        ownerUserUuid: _seller.uuid,
      );
      when(() => customersApi.create(any()))
          .thenAnswer((_) async => named('customer-server', 'Mercado Novo'));

      await syncNow();

      final payload =
          verify(() => customersApi.create(captureAny())).captured.single
              as Map;
      final row = (await db.query(
        'customers',
        where: 'uuid = ?',
        whereArgs: ['customer-server'],
      )).single;
      expect(payload['name'], 'Mercado Novo');
      expect(row['sync_status'], SyncStatus.synced.name);
    },
  );
}
