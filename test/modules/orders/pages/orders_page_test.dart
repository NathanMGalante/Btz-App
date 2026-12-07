import 'dart:async';

import 'package:field_orders/shared/session/session_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/models/order_filter.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/orders_controller.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/modules/orders/pages/order_conflict_page.dart';
import 'package:field_orders/modules/orders/pages/order_form_page.dart';
import 'package:field_orders/modules/orders/pages/orders_page.dart';
import 'package:field_orders/modules/orders/widgets/order_card.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/modules/sync/sync_state.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/settings_dao.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';

class MockOrdersRepository extends Mock implements OrdersRepository {}

class MockCustomersRepository extends Mock implements CustomersRepository {}

class MockSettingsDao extends Mock implements SettingsDao {}

class MockConnectivityService extends Mock implements ConnectivityService {}

class FakeSessionController extends SessionController {
  FakeSessionController(this.initial);

  final SessionState initial;

  @override
  SessionState build() => initial;
}

class FakeSyncController extends SyncController {
  FakeSyncController(this.initial);

  final SyncState initial;

  @override
  SyncState build() => initial;

  // ignore: use_setters_to_change_properties
  void emit(SyncState next) => state = next;
}

void main() {
  final user = User(
    uuid: 'user-1',
    name: 'Bia',
    email: 'bia@example.com',
    type: UserType.seller,
    createdAt: DateTime(2026, 12, 2),
  );

  final customer = Customer(
    uuid: 'customer-1',
    name: 'Mercado Bom Preço',
    document: '11222333000181',
    createdAt: DateTime(2026, 12, 1),
  );

  final pendingOrder = Order(
    localId: 1,
    status: OrderStatus.draft,
    customerUuid: customer.uuid,
    customerName: customer.name,
    total: 50.85,
    createdAt: DateTime(2026, 12, 3),
    updatedAt: DateTime(2026, 12, 3),
    syncStatus: SyncStatus.pending,
  );

  late MockOrdersRepository repository;
  late MockCustomersRepository customers;
  late MockSettingsDao settings;
  final connectivity = MockConnectivityService();

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    // Fonte de código do CNPJ no seletor: carrega antes do teste.
    AppTheme.code(Colors.black);
    await GoogleFonts.pendingFonts();
  });

  setUp(() {
    repository = MockOrdersRepository();
    customers = MockCustomersRepository();
    settings = MockSettingsDao();
    when(connectivity.isOnline).thenAnswer((_) async => false);
    when(() => settings.write(any(), any(), any())).thenAnswer((_) async {});
    when(() => settings.delete(any(), any())).thenAnswer((_) async {});
    when(
      () => repository.fetchPage(
        ownerUserUuid: any(named: 'ownerUserUuid'),
        page: any(named: 'page'),
        status: any(named: 'status'),
        customerUuid: any(named: 'customerUuid'),
      ),
    ).thenAnswer((_) async => []);
  });

  /// [savedCustomerUuid] = preferência gravada de uma sessão anterior.
  void givenSavedCustomer(String? savedCustomerUuid) =>
      when(() => settings.read(user.uuid, SettingsKeys.lastCustomerUuid))
          .thenAnswer((_) async => savedCustomerUuid);

  // Offline: a lista sai só do repositório (SQLite), sem chamada de rede.
  Future<ProviderContainer> pumpOrders(
    WidgetTester tester, {
    int pendingCount = 0,
  }) async {
    final container = ProviderContainer(
      overrides: [
        sessionControllerProvider.overrideWith(
          () => FakeSessionController(
            SessionState(status: SessionStatus.authenticated, user: user),
          ),
        ),
        syncControllerProvider.overrideWith(
          () => FakeSyncController(SyncState(pendingCount: pendingCount)),
        ),
        ordersRepositoryProvider.overrideWithValue(repository),
        customersRepositoryProvider.overrideWithValue(customers),
        settingsDaoProvider.overrideWithValue(settings),
        connectivityServiceProvider.overrideWithValue(connectivity),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light, home: const OrdersPage()),
      ),
    );
    return container;
  }

  /// Consultas da 1ª página dos pedidos de [customerUuid].
  int firstPageFetches(String customerUuid) => verify(
    () => repository.fetchPage(
      ownerUserUuid: user.uuid,
      page: 1,
      status: any(named: 'status'),
      customerUuid: customerUuid,
    ),
  ).callCount;

  testWidgets('sem cliente escolhido pede para selecionar e não lista', (
    tester,
  ) async {
    givenSavedCustomer(null);

    await pumpOrders(tester);
    await tester.pumpAndSettle();

    expect(
      find.text('Selecione um cliente para ver os pedidos'),
      findsOneWidget,
    );
    expect(find.text('Selecionar cliente'), findsOneWidget);
    verifyZeroInteractions(repository);
  });

  testWidgets('selecionar cliente grava a preferência e lista só os dele', (
    tester,
  ) async {
    givenSavedCustomer(null);
    when(
      () => customers.fetchPage(
        page: any(named: 'page'),
        search: any(named: 'search'),
      ),
    ).thenAnswer((_) async => [customer]);

    await pumpOrders(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Selecionar cliente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(customer.name));
    await tester.pumpAndSettle();

    verify(
      () => settings.write(
        user.uuid,
        SettingsKeys.lastCustomerUuid,
        customer.uuid,
      ),
    ).called(1);
    expect(firstPageFetches(customer.uuid), 1);
    // Seletor no topo mostra razão social e CNPJ.
    expect(find.text(customer.name), findsOneWidget);
    expect(find.text('11.222.333/0001-81'), findsOneWidget);
    expect(find.text('Trocar'), findsOneWidget);
  });

  testWidgets('reabrir pré-seleciona o último cliente e lista os pedidos', (
    tester,
  ) async {
    givenSavedCustomer(customer.uuid);
    when(() => customers.findByUuid(customer.uuid))
        .thenAnswer((_) async => customer);
    when(
      () => repository.fetchPage(
        ownerUserUuid: user.uuid,
        page: 1,
        status: any(named: 'status'),
        customerUuid: customer.uuid,
      ),
    ).thenAnswer((_) async => [pendingOrder]);

    await pumpOrders(tester, pendingCount: 1);
    await tester.pumpAndSettle();

    expect(find.text('Novo, criado offline'), findsOneWidget);
    expect(find.byTooltip('Pendente'), findsOneWidget);
    expect(find.text('1 alteração aguardando envio'), findsOneWidget);
    // Offline: "Sincronizar agora" desabilitado, com o motivo visível.
    final syncButton = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Sincronizar agora'),
    );
    expect(syncButton.onPressed, isNull);
    expect(
      find.text('Sem conexão. O envio começa quando a internet voltar.'),
      findsOneWidget,
    );
  });

  testWidgets('conflito de exclusão abre a resolução com o texto de exclusão', (
    tester,
  ) async {
    final deletionConflict = Order(
      localId: 2,
      serverUuid: 'order-2',
      status: OrderStatus.draft,
      customerUuid: customer.uuid,
      customerName: customer.name,
      total: 50.85,
      version: 1,
      createdAt: DateTime(2026, 12, 3),
      updatedAt: DateTime(2026, 12, 3),
      syncStatus: SyncStatus.conflict,
      serverSnapshot: Order(
        serverUuid: 'order-2',
        status: OrderStatus.draft,
        customerUuid: customer.uuid,
        customerName: customer.name,
        notes: 'Alterado no servidor',
        total: 50.85,
        version: 2,
        createdAt: DateTime(2026, 12, 3),
        updatedAt: DateTime(2026, 12, 4),
      ),
      isPendingDeletion: true,
    );
    givenSavedCustomer(customer.uuid);
    when(() => customers.findByUuid(customer.uuid))
        .thenAnswer((_) async => customer);
    when(
      () => repository.fetchPage(
        ownerUserUuid: user.uuid,
        page: 1,
        status: any(named: 'status'),
        customerUuid: customer.uuid,
      ),
    ).thenAnswer((_) async => [deletionConflict]);
    when(
      () => repository.findOrder(2, ownerUserUuid: any(named: 'ownerUserUuid')),
    ).thenAnswer((_) async => deletionConflict);

    await pumpOrders(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(OrderCard));
    await tester.pumpAndSettle();

    expect(find.byType(OrderConflictPage), findsOneWidget);
    expect(find.text('Excluir mesmo assim'), findsOneWidget);
  });

  testWidgets('cliente salvo que saiu do cache limpa a preferência', (
    tester,
  ) async {
    givenSavedCustomer('sumido');
    when(() => customers.findByUuid('sumido')).thenAnswer((_) async => null);

    await pumpOrders(tester);
    await tester.pumpAndSettle();

    verify(() => settings.delete(user.uuid, SettingsKeys.lastCustomerUuid))
        .called(1);
    expect(
      find.text('Selecione um cliente para ver os pedidos'),
      findsOneWidget,
    );
  });

  testWidgets('cliente sem pedidos: "Novo pedido" abre o form preenchido', (
    tester,
  ) async {
    givenSavedCustomer(customer.uuid);
    when(() => customers.findByUuid(customer.uuid))
        .thenAnswer((_) async => customer);

    await pumpOrders(tester);
    await tester.pumpAndSettle();

    expect(find.text('Nenhum pedido para este cliente'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Novo pedido'));
    await tester.pumpAndSettle();

    expect(find.byType(OrderFormPage), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(OrderFormPage),
        matching: find.text(customer.name),
      ),
      findsOneWidget,
    );
  });

  testWidgets('chips na ordem Todos, Rascunho, Pendente, Enviado, Faturado', (
    tester,
  ) async {
    givenSavedCustomer(customer.uuid);
    when(() => customers.findByUuid(customer.uuid))
        .thenAnswer((_) async => customer);

    await pumpOrders(tester);
    await tester.pumpAndSettle();

    expect(
      [
        for (final chip in tester.widgetList<ChoiceChip>(
          find.byType(ChoiceChip),
        ))
          (chip.label as Text).data,
      ],
      ['Todos', 'Rascunho', 'Pendente', 'Enviado', 'Faturado'],
    );
  });

  testWidgets('toques rápidos nos chips fazem uma consulta, do último', (
    tester,
  ) async {
    givenSavedCustomer(customer.uuid);
    when(() => customers.findByUuid(customer.uuid))
        .thenAnswer((_) async => customer);

    await pumpOrders(tester);
    await tester.pumpAndSettle();
    clearInteractions(repository);

    final last = OrderFilter.values.last;
    for (final filter in OrderFilter.values) {
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, filter.label));
      await tester.tap(find.widgetWithText(ChoiceChip, filter.label));
      await tester.pump();
    }
    // Chip responde na hora; a consulta ainda não saiu.
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, last.label))
          .selected,
      isTrue,
    );
    verifyNever(
      () => repository.fetchPage(
        ownerUserUuid: any(named: 'ownerUserUuid'),
        page: any(named: 'page'),
        status: any(named: 'status'),
        customerUuid: any(named: 'customerUuid'),
      ),
    );

    await tester.pump(AppDurations.filterDebounce);
    await tester.pumpAndSettle();
    verify(
      () => repository.fetchPage(
        ownerUserUuid: any(named: 'ownerUserUuid'),
        page: 1,
        status: last,
        customerUuid: customer.uuid,
      ),
    ).called(1);
    verifyNoMoreInteractions(repository);
    // Com filtro, vazio não oferece criar.
    expect(find.text('Nenhum pedido com status ${last.label}'), findsOneWidget);
  });

  testWidgets('"Trocar" para outro cliente recarrega a lista dele', (
    tester,
  ) async {
    final other = Customer(
      uuid: 'customer-2',
      name: 'Padaria Sol',
      document: '11222333000262',
      createdAt: DateTime(2026, 12, 1),
    );
    givenSavedCustomer(customer.uuid);
    when(() => customers.findByUuid(customer.uuid))
        .thenAnswer((_) async => customer);
    when(
      () => customers.fetchPage(
        page: any(named: 'page'),
        search: any(named: 'search'),
      ),
    ).thenAnswer((_) async => [other]);

    await pumpOrders(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trocar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(other.name));
    await tester.pumpAndSettle();

    expect(firstPageFetches(other.uuid), 1);
    expect(find.text(other.name), findsOneWidget);
    expect(find.text(customer.name), findsNothing);
  });

  testWidgets('escolha durante a carga da preferência vence ("Ver pedidos")', (
    tester,
  ) async {
    final other = Customer(
      uuid: 'customer-2',
      name: 'Padaria Sol',
      document: '11222333000262',
      createdAt: DateTime(2026, 12, 1),
    );
    final savedRead = Completer<String?>();
    when(() => settings.read(user.uuid, SettingsKeys.lastCustomerUuid))
        .thenAnswer((_) => savedRead.future);
    when(() => customers.findByUuid(customer.uuid))
        .thenAnswer((_) async => customer);

    final container = await pumpOrders(tester);
    await container
        .read(ordersControllerProvider.notifier)
        .selectCustomer(other);
    savedRead.complete(customer.uuid);
    await tester.pumpAndSettle();

    expect(find.text(other.name), findsOneWidget);
    expect(firstPageFetches(other.uuid), 1);
    verifyNever(
      () => repository.fetchPage(
        ownerUserUuid: any(named: 'ownerUserUuid'),
        page: any(named: 'page'),
        status: any(named: 'status'),
        customerUuid: customer.uuid,
      ),
    );
  });

  testWidgets('fim do sync durante a carga não deixa lista vazia falsa', (
    tester,
  ) async {
    final savedRead = Completer<String?>();
    when(() => settings.read(user.uuid, SettingsKeys.lastCustomerUuid))
        .thenAnswer((_) => savedRead.future);
    when(() => customers.findByUuid(customer.uuid))
        .thenAnswer((_) async => customer);
    when(
      () => repository.fetchPage(
        ownerUserUuid: user.uuid,
        page: 1,
        status: any(named: 'status'),
        customerUuid: customer.uuid,
      ),
    ).thenAnswer((_) async => [pendingOrder]);

    final container = await pumpOrders(tester);
    final sync =
        container.read(syncControllerProvider.notifier) as FakeSyncController;
    sync.emit(const SyncState(isSyncing: true));
    await tester.pump();
    sync.emit(const SyncState());
    await tester.pump();
    savedRead.complete(customer.uuid);
    await tester.pumpAndSettle();

    expect(find.text('Nenhum pedido para este cliente'), findsNothing);
    expect(find.text('Novo, criado offline'), findsOneWidget);
    expect(firstPageFetches(customer.uuid), 1);
  });

  testWidgets('falha ao ler a preferência pede para selecionar', (
    tester,
  ) async {
    when(() => settings.read(user.uuid, SettingsKeys.lastCustomerUuid))
        .thenThrow(Exception('database is locked'));

    await pumpOrders(tester);
    await tester.pumpAndSettle();

    expect(
      find.text('Selecione um cliente para ver os pedidos'),
      findsOneWidget,
    );
  });

  testWidgets('cliente escolhido editado atualiza o seletor sem recarregar', (
    tester,
  ) async {
    givenSavedCustomer(customer.uuid);
    when(() => customers.findByUuid(customer.uuid))
        .thenAnswer((_) async => customer);

    final container = await pumpOrders(tester);
    await tester.pumpAndSettle();
    container
        .read(ordersControllerProvider.notifier)
        .refreshSelectedCustomer(
          Customer(
            uuid: customer.uuid,
            name: 'Mercado Novo Ltda',
            document: '11222333000262',
            createdAt: customer.createdAt,
          ),
        );
    await tester.pumpAndSettle();

    expect(find.text('Mercado Novo Ltda'), findsOneWidget);
    expect(find.text('11.222.333/0002-62'), findsOneWidget);
    expect(firstPageFetches(customer.uuid), 1);
  });
}
