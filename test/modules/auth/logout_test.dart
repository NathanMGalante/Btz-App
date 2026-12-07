import 'dart:async';

import 'package:field_orders/shared/session/session_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/auth/auth_api.dart';
import 'package:field_orders/modules/auth/auth_controller.dart';
import 'package:field_orders/modules/auth/models/logout_mode.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/models/order_item.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/orders_api.dart';
import 'package:field_orders/modules/orders/orders_controller.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/shared/database/app_database.dart';
import 'package:field_orders/shared/database/catalog_sync_queue_dao.dart';
import 'package:field_orders/shared/database/customers_dao.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/settings_dao.dart';
import 'package:field_orders/shared/database/sync_queue_dao.dart';
import 'package:field_orders/shared/models/api_response.dart';
import 'package:field_orders/shared/models/catalog_entity.dart';
import 'package:field_orders/shared/models/catalog_operation.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/network/rest_client.dart';
import 'package:field_orders/shared/providers/core_providers.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/storage/secure_storage_service.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockSecureStorage extends Mock implements SecureStorageService {}

class MockConnectivity extends Mock implements ConnectivityService {}

class MockRestClient extends Mock implements RestClient {}

class MockAuthApi extends Mock implements AuthApi {}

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
final _customer = Customer(
  uuid: 'customer-1',
  name: 'Mercado Bom Preço Ltda',
  document: '11222333000181',
  createdAt: DateTime(2026, 12, 1),
);
const _coffee = OrderItem(
  productUuid: 'product-1',
  productName: 'Café Torrado 500g',
  quantity: 2,
  unitPrice: 18.90,
  position: 1,
);

/// Pedido do [_seller] como o servidor devolve.
Order _serverOrder() => Order(
  serverUuid: 'order-1',
  status: OrderStatus.draft,
  customerUuid: _customer.uuid,
  customerName: _customer.name,
  sellerUuid: _seller.uuid,
  sellerName: _seller.name,
  total: 37.80,
  version: 1,
  createdAt: DateTime(2026, 12, 3),
  updatedAt: DateTime(2026, 12, 3),
);

void main() {
  sqfliteFfiInit();

  late Database db;
  late MockSecureStorage storage;
  late MockAuthApi authApi;
  late MockOrdersApi ordersApi;
  late ProviderContainer container;

  SyncQueueDao queue() => SyncQueueDao(db);
  SettingsDao settings() => SettingsDao(db);
  AuthController auth() => container.read(authControllerProvider.notifier);

  /// Sessão do [_seller] aberta, com [isOnline] fixo.
  Future<void> signIn({required bool isOnline}) async {
    final connectivity = MockConnectivity();
    final restClient = MockRestClient();
    when(() => connectivity.onStatusChange)
        .thenAnswer((_) => const Stream.empty());
    when(connectivity.isOnline).thenAnswer((_) async => isOnline);
    when(() => restClient.onSessionInvalid)
        .thenAnswer((_) => const Stream.empty());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        secureStorageProvider.overrideWithValue(storage),
        connectivityServiceProvider.overrideWithValue(connectivity),
        restClientProvider.overrideWithValue(restClient),
        authApiProvider.overrideWithValue(authApi),
        ordersApiProvider.overrideWithValue(ordersApi),
        isOnlineProvider.overrideWith((ref) => Stream.value(isOnline)),
      ],
    );
    addTearDown(container.dispose);
    container.listen(isOnlineProvider, (_, _) {});
    await container.read(isOnlineProvider.future);
    await container
        .read(sessionControllerProvider.notifier)
        .signIn(
          token: 'token',
          expiresAt: DateTime.now().add(const Duration(hours: 1)),
          user: _seller,
        );
  }

  Future<int> createOrder(User user) => container
      .read(ordersRepositoryProvider)
      .create(user: user, customer: _customer, items: [_coffee]);

  setUpAll(() {
    registerFallbackValue(<String, dynamic>{});
    registerFallbackValue(DateTime(2026));
  });

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    storage = MockSecureStorage();
    authApi = MockAuthApi();
    ordersApi = MockOrdersApi();
    when(() => storage.setToken(any())).thenAnswer((_) async {});
    when(() => storage.setExpiresAt(any())).thenAnswer((_) async {});
    when(() => storage.setUser(any())).thenAnswer((_) async {});
    when(() => storage.deleteToken()).thenAnswer((_) async {});
    when(() => storage.deleteExpiresAt()).thenAnswer((_) async {});
    when(() => storage.deleteUser()).thenAnswer((_) async {});
    when(() => authApi.logout()).thenAnswer((_) async {});
  });
  tearDown(() => db.close());

  test('online: envia a fila antes e wipe apaga só o usuário', () async {
    await signIn(isOnline: true);
    when(() => ordersApi.create(any())).thenAnswer(
      (_) async => Order(
        serverUuid: 'order-1',
        status: OrderStatus.draft,
        customerUuid: _customer.uuid,
        customerName: _customer.name,
        sellerUuid: _seller.uuid,
        sellerName: _seller.name,
        total: 37.80,
        version: 1,
        createdAt: DateTime(2026, 12, 3),
        updatedAt: DateTime(2026, 12, 3),
      ),
    );
    final mine = await createOrder(_seller);
    final other = await createOrder(_otherSeller);
    await settings().write(_seller.uuid, SettingsKeys.themeMode, 'dark');
    await settings().write(_otherSeller.uuid, SettingsKeys.themeMode, 'light');
    await CustomersDao(db).upsertAll([_customer.toMap()]);

    expect(await auth().prepareLogout(), 0);
    await auth().logout(mode: LogoutMode.wipe);

    final orders = container.read(ordersDaoProvider);
    expect(
      await orders.findByLocalId(mine, ownerUserUuid: _seller.uuid),
      isNull,
    );
    expect(await settings().read(_seller.uuid, SettingsKeys.themeMode), isNull);
    expect(
      await orders.findByLocalId(other, ownerUserUuid: _otherSeller.uuid),
      isNotNull,
    );
    expect(await queue().countPendingOrders(_otherSeller.uuid), 1);
    expect(
      await settings().read(_otherSeller.uuid, SettingsKeys.themeMode),
      'light',
    );
    expect(await CustomersDao(db).findByUuid(_customer.uuid), isNotNull);
    verify(() => authApi.logout()).called(1);
    verify(() => storage.deleteToken()).called(1);
    expect(
      container.read(sessionControllerProvider).status,
      SessionStatus.unauthenticated,
    );
  });

  test('offline: devolve pendências e keepPending mantém a fila', () async {
    await signIn(isOnline: false);
    await createOrder(_seller);
    await settings().write(_seller.uuid, SettingsKeys.themeMode, 'dark');

    expect(await auth().prepareLogout(), 1);
    await auth().logout(mode: LogoutMode.keepPending);

    verifyNever(() => ordersApi.create(any()));
    expect(await queue().countPendingOrders(_seller.uuid), 1);
    expect(await settings().read(_seller.uuid, SettingsKeys.themeMode), 'dark');
    verify(() => storage.deleteUser()).called(1);
  });

  test('offline: pendências contam clientes/produtos do usuário', () async {
    await signIn(isOnline: false);
    await createOrder(_seller);
    final catalog = CatalogSyncQueueDao(db);
    for (final (owner, entity) in [
      (_seller, CatalogEntity.customer),
      (_seller, CatalogEntity.product),
      (_otherSeller, CatalogEntity.customer),
    ]) {
      await catalog.enqueue(
        ownerUserUuid: owner.uuid,
        entity: entity,
        entityUuid: 'local-${owner.uuid}-${entity.name}',
        operation: CatalogOperation.create,
        payload: const {},
      );
    }

    expect(await auth().prepareLogout(), 3);
  });

  test('wipe com pendência descarta a fila do usuário', () async {
    await signIn(isOnline: false);
    await createOrder(_seller);

    await auth().logout(mode: LogoutMode.wipe);

    expect(await queue().countPendingOrders(_seller.uuid), 0);
    expect(
      container.read(sessionControllerProvider).status,
      SessionStatus.unauthenticated,
    );
  });

  test('API de logout travada não prende a saída', () async {
    await signIn(isOnline: true);
    when(() => authApi.logout()).thenAnswer((_) => Completer<void>().future);

    await auth().logout(mode: LogoutMode.keepPending);

    expect(
      container.read(sessionControllerProvider).status,
      SessionStatus.unauthenticated,
    );
  });

  test(
    'GET lento que volta após o wipe não recria dados de quem saiu',
    () async {
      await signIn(isOnline: true);
      await CustomersDao(db).upsertAll([_customer.toMap()]);
      final page = Completer<ApiResponse<List<Order>>>();
      when(() => ordersApi.list(page: 1, customerUuid: _customer.uuid))
          .thenAnswer((_) => page.future);
      final leaving = Completer<void>();
      when(() => authApi.logout()).thenAnswer((_) => leaving.future);
      container.listen(ordersControllerProvider, (_, _) {});
      final orders = container.read(ordersControllerProvider.notifier);
      await orders.selectCustomer(_customer);
      final fetching = orders.fetchPage(1, onRefreshError: (_) {});
      await pumpEventQueue();

      expect(await auth().prepareLogout(), 0);
      final logout = auth().logout(mode: LogoutMode.wipe);
      await pumpEventQueue();
      // Wipe feito, sessão ainda aberta esperando o servidor.
      verify(() => authApi.logout()).called(1);
      page.complete(
        ApiResponse(status: 200, message: 'ok', data: [_serverOrder()]),
      );
      await fetching;
      leaving.complete();
      await logout;

      expect(
        await container
            .read(ordersDaoProvider)
            .fetchPage(ownerUserUuid: _seller.uuid, limit: 10, offset: 0),
        isEmpty,
      );
    },
  );

  group('com envio falhando antes do Sair', () {
    late int sends;

    Future<void> prepareWithPending() async {
      await signIn(isOnline: true);
      sends = 0;
      when(() => ordersApi.create(any())).thenAnswer((_) async {
        sends++;
        throw const ApiException(status: 500, message: 'Erro no servidor');
      });
      await createOrder(_seller);
      expect(await auth().prepareLogout(), 1);
      sends = 0;
    }

    test('descartar: nada é enviado durante o diálogo nem depois', () async {
      await prepareWithPending();

      await container.read(syncControllerProvider.notifier).syncNow();
      await auth().logout(mode: LogoutMode.wipe);

      expect(sends, 0);
      expect(await queue().countPendingOrders(_seller.uuid), 0);
    });

    test('"Ficar e sincronizar" volta a enviar', () async {
      await prepareWithPending();
      when(() => ordersApi.create(any())).thenAnswer((_) async {
        sends++;
        return _serverOrder();
      });

      await auth().cancelLogout();

      expect(sends, 1);
      expect(await queue().countPendingOrders(_seller.uuid), 0);
    });

    test('wipe falho mantém os dados e volta a enviar', () async {
      await prepareWithPending();
      when(() => ordersApi.create(any())).thenAnswer((_) async {
        sends++;
        return _serverOrder();
      });
      await db.execute(
        'CREATE TRIGGER block_wipe BEFORE DELETE ON app_settings '
        "BEGIN SELECT RAISE(ABORT, 'db'); END",
      );
      await settings().write(_seller.uuid, SettingsKeys.themeMode, 'dark');

      await expectLater(
        auth().logout(mode: LogoutMode.wipe),
        throwsA(isA<DatabaseException>()),
      );

      expect(sends, 1);
      expect(await queue().countPendingOrders(_seller.uuid), 0);
    });

    test('signOut falho volta a enviar', () async {
      await prepareWithPending();
      when(() => ordersApi.create(any())).thenAnswer((_) async {
        sends++;
        return _serverOrder();
      });
      when(() => storage.deleteToken()).thenThrow(StateError('storage'));

      await expectLater(
        auth().logout(mode: LogoutMode.keepPending),
        throwsStateError,
      );

      expect(sends, 1);
      expect(await queue().countPendingOrders(_seller.uuid), 0);
    });
  });
}
