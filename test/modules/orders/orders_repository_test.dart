import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_item.dart';
import 'package:field_orders/modules/orders/models/order_rule_exception.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/orders_api.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/shared/database/app_database.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/database/orders_dao.dart';
import 'package:field_orders/shared/database/sync_queue_dao.dart';
import 'package:field_orders/shared/models/api_response.dart';
import 'package:field_orders/shared/models/sync_operation.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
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
  final other = User(
    uuid: 'user-2',
    name: 'Caio',
    email: 'caio@example.com',
    type: UserType.seller,
    createdAt: DateTime(2026, 12, 2),
  );
  const coffee = OrderItem(
    productUuid: 'product-1',
    productName: 'Café Torrado 500g',
    quantity: 2,
    unitPrice: 18.90,
    position: 1,
  );

  late Database db;
  late SyncQueueDao queueDao;
  late MockOrdersApi api;
  late OrdersRepository repository;

  Order serverOrder({String notes = 'do servidor', int version = 1}) => Order(
    serverUuid: 'order-1',
    status: OrderStatus.draft,
    customerUuid: customer.uuid,
    customerName: customer.name,
    sellerUuid: seller.uuid,
    sellerName: seller.name,
    notes: notes,
    total: 37.80,
    version: version,
    createdAt: DateTime(2026, 12, 3),
    updatedAt: DateTime(2026, 12, 3),
  );

  Future<void> refreshFromServer(Order order) {
    when(() => api.list(page: any(named: 'page'))).thenAnswer(
      (_) async => ApiResponse(status: 200, message: 'ok', data: [order]),
    );
    return repository.refresh(
      canContinue: () => true,
      ownerUserUuid: seller.uuid,
      page: 1,
    );
  }

  Future<Order> find(int localId) async =>
      (await repository.findOrder(localId, ownerUserUuid: seller.uuid))!;

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    queueDao = SyncQueueDao(db);
    api = MockOrdersApi();
    repository = OrdersRepository(OrdersDao(db), api);
  });
  tearDown(() => db.close());

  test(
    'should save the order locally and queue the upload when created offline',
    () async {
      final localId = await repository.create(
        user: seller,
        customer: customer,
        items: [coffee],
      );

      final order = await find(localId);
      expect(order.syncStatus, SyncStatus.pending);
      expect(order.total, 37.8);
      final entry = (await queueDao.peek(seller.uuid))!;
      expect(entry[SyncQueueTable.operation], SyncOperation.create.name);
      verifyZeroInteractions(api);
    },
  );

  test('should save the local change when editing a draft', () async {
    final localId = await repository.create(
      user: seller,
      customer: customer,
      items: [coffee],
    );

    await repository.update(
      user: seller,
      order: (await find(localId)).copyWith(notes: 'Entregar cedo'),
    );

    final order = await find(localId);
    expect(order.notes, 'Entregar cedo');
    expect(order.syncStatus, SyncStatus.pending);
  });

  test(
    'should not overwrite a pending order when refreshing from the server',
    () async {
      await refreshFromServer(serverOrder());
      final synced = (await repository.fetchPage(
        ownerUserUuid: seller.uuid,
        page: 1,
      )).single;
      await repository.update(
        user: seller,
        order: synced.copyWith(notes: 'editado offline', items: [coffee]),
      );

      await refreshFromServer(
        serverOrder(notes: 'mudou no servidor', version: 2),
      );

      final order = await find(synced.localId!);
      expect(order.syncStatus, SyncStatus.pending);
      expect(order.notes, 'editado offline');
    },
  );

  test('should not let a seller invoice a sent order', () async {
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
  });

  test("should not show one user's orders and queue to another user", () async {
    await repository.create(user: other, customer: customer, items: [coffee]);

    expect(
      await repository.fetchPage(ownerUserUuid: seller.uuid, page: 1),
      isEmpty,
    );
    expect(await queueDao.peek(seller.uuid), isNull);
  });

  test('should remove only the logged-out user data on logout', () async {
    final mine = await repository.create(
      user: seller,
      customer: customer,
      items: [coffee],
    );
    final theirs = await repository.create(
      user: other,
      customer: customer,
      items: [coffee],
    );

    await OrdersDao(db).deleteOwnerData(seller.uuid);

    expect(
      await repository.findOrder(mine, ownerUserUuid: seller.uuid),
      isNull,
    );
    expect(await queueDao.peek(seller.uuid), isNull);
    expect(
      await repository.findOrder(theirs, ownerUserUuid: other.uuid),
      isNotNull,
    );
    expect(await queueDao.countByOrder(theirs), 1);
  });
}
