import 'dart:async';

import 'package:field_orders/shared/session/session_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/orders_controller.dart';
import 'package:field_orders/shared/database/app_database.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockCustomersRepository extends Mock implements CustomersRepository {}

class FakeSessionController extends SessionController {
  FakeSessionController(this.initial);

  final SessionState initial;

  @override
  SessionState build() => initial;

  void signInAs(User? user) => state = user == null
      ? const SessionState(status: SessionStatus.unauthenticated)
      : SessionState(status: SessionStatus.authenticated, user: user);
}

void main() {
  sqfliteFfiInit();

  User seller(String uuid, String name) => User(
    uuid: uuid,
    name: name,
    email: '$name@example.com',
    type: UserType.seller,
    createdAt: DateTime(2026, 12, 2),
  );
  final joao = seller('user-joao', 'joao');
  final bia = seller('user-bia', 'bia');
  final alfa = Customer(
    uuid: 'customer-alfa',
    name: 'Alfa',
    document: '11.222.333/0001-81',
    createdAt: DateTime(2026, 12, 3),
  );

  late Database db;
  late ProviderContainer container;
  late MockCustomersRepository customers;

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    customers = MockCustomersRepository();
    when(() => customers.findByUuid(alfa.uuid)).thenAnswer((_) async => alfa);
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        customersRepositoryProvider.overrideWithValue(customers),
        sessionControllerProvider.overrideWith(
          () => FakeSessionController(
            SessionState(status: SessionStatus.authenticated, user: joao),
          ),
        ),
      ],
    );
    // Provider autoDispose: o listener faz o papel da aba Pedidos aberta.
    container.listen(ordersControllerProvider, (_, _) {});
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });

  FakeSessionController session() =>
      container.read(sessionControllerProvider.notifier)
          as FakeSessionController;
  Customer? selected() => container.read(ordersControllerProvider).customer;

  test('cliente escolhido não passa de um usuário para outro', () async {
    await container
        .read(ordersControllerProvider.notifier)
        .selectCustomer(alfa);

    session().signInAs(null);
    expect(selected(), isNull);

    session().signInAs(bia);
    container.read(ordersControllerProvider);
    await pumpEventQueue();
    expect(selected(), isNull);

    // De volta ao João: a preferência dele volta.
    session().signInAs(joao);
    container.read(ordersControllerProvider);
    await pumpEventQueue();
    expect(selected()?.uuid, alfa.uuid);
  });

  test('leitura do cliente de um usuário não vaza após troca', () async {
    await container
        .read(ordersControllerProvider.notifier)
        .selectCustomer(alfa);
    session().signInAs(bia);
    container.read(ordersControllerProvider);
    await pumpEventQueue();

    final lookup = Completer<Customer?>();
    when(() => customers.findByUuid(alfa.uuid))
        .thenAnswer((_) => lookup.future);
    session().signInAs(joao);
    container.read(ordersControllerProvider);
    await pumpEventQueue();
    // Leitura do João em voo; troca para a Bia antes de terminar.
    session().signInAs(bia);
    container.read(ordersControllerProvider);
    lookup.complete(alfa);
    await pumpEventQueue();

    expect(selected(), isNull);
  });
}
