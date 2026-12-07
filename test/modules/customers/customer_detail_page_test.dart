import 'package:field_orders/shared/session/session_status.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/customers/pages/customer_detail_page.dart';
import 'package:field_orders/modules/customers/pages/customer_form_page.dart';
import 'package:field_orders/modules/customers/pages/customers_page.dart';
import 'package:field_orders/modules/orders/orders_controller.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/modules/orders/orders_state.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/modules/sync/sync_state.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';

class MockCustomersRepository extends Mock implements CustomersRepository {}

class MockConnectivityService extends Mock implements ConnectivityService {}

class MockOrdersRepository extends Mock implements OrdersRepository {}

class FakeSessionController extends SessionController {
  FakeSessionController(this.initial);

  final SessionState initial;

  @override
  SessionState build() => initial;
}

class FakeSyncController extends SyncController {
  @override
  SyncState build() => const SyncState();
}

class FakeOrdersController extends OrdersController {
  FakeOrdersController(this.selected);

  final Customer selected;

  @override
  OrdersState build() => OrdersState(customer: selected);
}

void main() {
  final customer = Customer(
    uuid: 'customer-1',
    name: 'Mercado Bom Preço Ltda',
    document: '11222333000181',
    city: 'São Paulo',
    state: 'SP',
    createdAt: DateTime(2026, 12, 3),
  );
  final user = User(
    uuid: 'user-1',
    name: 'Bia',
    email: 'bia@example.com',
    type: UserType.seller,
    createdAt: DateTime(2026, 12, 2),
  );

  late MockOrdersRepository ordersRepository;
  late MockConnectivityService connectivity;

  setUp(() {
    ordersRepository = MockOrdersRepository();
    connectivity = MockConnectivityService();
    when(connectivity.isOnline).thenAnswer((_) async => false);
  });

  // Repositório de pedidos mockado prova que a tela não lista pedidos.
  List<Override> hubOverrides({required bool isOnline}) => [
    sessionControllerProvider.overrideWith(
      () => FakeSessionController(
        SessionState(status: SessionStatus.authenticated, user: user),
      ),
    ),
    syncControllerProvider.overrideWith(FakeSyncController.new),
    ordersRepositoryProvider.overrideWithValue(ordersRepository),
    connectivityServiceProvider.overrideWithValue(connectivity),
    isOnlineProvider.overrideWith((ref) => Stream.value(isOnline)),
  ];

  // Linha marcada como diferente (label do Semantics do VersionCompare).
  Finder diffMark(String label) => find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        widget.properties.label == '$label diferente entre as versões',
  );

  setUpAll(() async {
    registerFallbackValue(customer);
    await initializeDateFormatting('pt_BR');
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    // Fonte de código do CNPJ no cabeçalho: carrega antes, senão sobra
    // callback de fonte no fim do teste.
    AppTheme.code(Colors.black);
    await GoogleFonts.pendingFonts();
  });

  testWidgets('tocar no card abre as informações, sem campos editáveis', (
    tester,
  ) async {
    final repository = MockCustomersRepository();
    when(
      () => repository.fetchPage(
        page: any(named: 'page'),
        search: '',
      ),
    ).thenAnswer((_) async => [customer]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          customersRepositoryProvider.overrideWithValue(repository),
          ...hubOverrides(isOnline: true),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const CustomersPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(customer.name));
    await tester.pumpAndSettle();

    expect(find.byType(CustomerDetailPage), findsOneWidget);
    expect(find.byType(CustomerFormPage), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('11.222.333/0001-81'), findsOneWidget);
    expect(find.text('São Paulo/SP'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    // Só informações: pedidos ficam na aba Pedidos.
    expect(find.text('Pedidos deste cliente'), findsNothing);
    expect(find.text('Novo pedido'), findsNothing);
    verifyZeroInteractions(ordersRepository);
  });

  testWidgets('Editar abre o formulário e salvar mostra os dados novos', (
    tester,
  ) async {
    final repository = MockCustomersRepository();
    when(
      () => repository.save(
        any(),
        isNew: false,
        isOnline: false,
        ownerUserUuid: user.uuid,
      ),
    ).thenAnswer((_) async => null);
    when(
      () => repository.findByUuid(
        customer.uuid,
        document: any(named: 'document'),
      ),
    ).thenAnswer((_) async => null);
    var savedCount = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          customersRepositoryProvider.overrideWithValue(repository),
          ...hubOverrides(isOnline: true),
          // Cliente já escolhido na aba Pedidos.
          ordersControllerProvider.overrideWith(
            () => FakeOrdersController(customer),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: CustomerDetailPage(
            customer: customer,
            onSaved: () => savedCount++,
          ),
        ),
      ),
    );
    await tester.pump();
    // Provider autoDispose: o listener faz o papel da aba Pedidos aberta.
    final orders = ProviderScope.containerOf(
      tester.element(find.byType(CustomerDetailPage)),
    ).listen(ordersControllerProvider, (_, _) {});
    addTearDown(orders.close);

    await tester.tap(find.byTooltip('Editar cliente'));
    await tester.pumpAndSettle();
    expect(find.byType(CustomerFormPage), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Razão social'),
      'Mercado Novo Ltda',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'CNPJ'),
      '11444777000161',
    );
    await tester.ensureVisible(find.text('Salvar'));
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(find.byType(CustomerFormPage), findsNothing);
    expect(find.text('Mercado Novo Ltda'), findsOneWidget);
    expect(savedCount, 1);
    // Seletor de Pedidos mostra os dados novos.
    final selected = orders.read().customer;
    expect(selected?.name, 'Mercado Novo Ltda');
    // Mock devolve o modelo como o formulário enviou (mascarado).
    expect(selected?.document, '11.444.777/0001-61');
  });

  testWidgets('offline: Editar habilitado e indicador no topo', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: hubOverrides(isOnline: false),
        child: MaterialApp(
          theme: AppTheme.light,
          home: CustomerDetailPage(customer: customer),
        ),
      ),
    );
    await tester.pump();

    final button = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.edit_outlined),
    );
    expect(button.onPressed, isNotNull);
    expect(find.byTooltip('Editar cliente'), findsOneWidget);
    expect(find.text('Sincronizado'), findsOneWidget);
  });

  testWidgets('erro: motivo no detalhe e "Corrigir" abre o formulário', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: hubOverrides(isOnline: false),
        child: MaterialApp(
          theme: AppTheme.light,
          home: CustomerDetailPage(
            customer: Customer(
              uuid: customer.uuid,
              name: customer.name,
              document: customer.document,
              createdAt: customer.createdAt,
              syncStatus: SyncStatus.rejected,
              conflictReason: 'CNPJ inválido',
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Erro'), findsOneWidget);
    expect(find.text('Erro: CNPJ inválido'), findsOneWidget);
    expect(find.text('Usar o do servidor'), findsNothing);

    await tester.tap(find.text('Corrigir'));
    await tester.pumpAndSettle();
    expect(find.byType(CustomerFormPage), findsOneWidget);
  });

  testWidgets('conflito: compara e "Usar o do servidor" chama o repositório', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 3200);
    addTearDown(tester.view.reset);
    final repository = MockCustomersRepository();
    final mine = Customer(
      uuid: 'local-1',
      name: 'Mercado Bom Preço',
      document: customer.document,
      createdAt: customer.createdAt,
      syncStatus: SyncStatus.conflict,
      conflictReason: 'CNPJ já cadastrado',
      serverSnapshot: customer,
    );
    when(() => repository.useServerVersion(mine)).thenAnswer((_) async {});
    when(() => repository.findByUuid(any(), document: any(named: 'document')))
        .thenAnswer((_) async => customer);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...hubOverrides(isOnline: false),
          customersRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: CustomerDetailPage(customer: mine),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('CNPJ já cadastrado'), findsOneWidget);
    expect(find.text('Versão do servidor'), findsOneWidget);
    // Razão social e Cidade/UF diferem; CNPJ igual.
    expect(diffMark('Razão social'), findsNWidgets(2));
    expect(diffMark('CNPJ'), findsNothing);
    expect(find.text('Editar e reenviar'), findsOneWidget);

    await tester.tap(find.text('Usar o do servidor'));
    await tester.pumpAndSettle();
    verify(() => repository.useServerVersion(mine)).called(1);
    // Relido do cache: já é o cliente do servidor, sem conflito.
    expect(find.text('Usar o do servidor'), findsNothing);
  });

  testWidgets(
    'conflito: telefone mascarado nos dois lados e botões empilhados',
    (tester) async {
      // 360 de largura lógica: celular.
      tester.view.physicalSize = const Size(1080, 3200);
      addTearDown(tester.view.reset);
      final server = Customer(
        uuid: customer.uuid,
        name: customer.name,
        document: customer.document,
        phone: '4133331515',
        createdAt: customer.createdAt,
      );
      final mine = Customer(
        uuid: 'local-1',
        name: customer.name,
        document: customer.document,
        phone: '(41) 3333-1515',
        createdAt: customer.createdAt,
        syncStatus: SyncStatus.conflict,
        serverSnapshot: server,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: hubOverrides(isOnline: false),
          child: MaterialApp(
            theme: AppTheme.light,
            home: CustomerDetailPage(customer: mine),
          ),
        ),
      );
      await tester.pump();

      // Sua versão, servidor e o cabeçalho de informações.
      expect(find.text('(41) 3333-1515'), findsNWidgets(3));
      expect(diffMark('Telefone'), findsNothing);
      // Empilhados: primário em cima.
      final primary = tester.getRect(find.text('Editar e reenviar'));
      final secondary = tester.getRect(find.text('Usar o do servidor'));
      expect(primary.bottom, lessThan(secondary.top));
    },
  );

  testWidgets('tocar no CNPJ ou no telefone copia e avisa', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: hubOverrides(isOnline: false),
        child: MaterialApp(
          theme: AppTheme.light,
          home: CustomerDetailPage(
            customer: customer.copyWith(phone: '11987654321'),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('11.222.333/0001-81'));
    await tester.pump();
    expect(copied, ['11.222.333/0001-81']);
    expect(find.text('Copiado'), findsOneWidget);

    await tester.tap(find.widgetWithText(ListTile, 'Telefone'));
    await tester.pump();
    expect(copied.last, '(11) 98765-4321');
  });

  group('lista vazia', () {
    Future<void> pumpEmpty(WidgetTester tester, {required bool isOnline}) {
      final repository = MockCustomersRepository();
      when(
        () => repository.fetchPage(
          page: any(named: 'page'),
          search: any(named: 'search'),
        ),
      ).thenAnswer((_) async => []);
      return tester.pumpWidget(
        ProviderScope(
          overrides: [
            customersRepositoryProvider.overrideWithValue(repository),
            ...hubOverrides(isOnline: isOnline),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const CustomersPage(),
          ),
        ),
      );
    }

    testWidgets('isOnline: "Novo cliente" no centro abre o formulário', (
      tester,
    ) async {
      await pumpEmpty(tester, isOnline: true);
      await tester.pumpAndSettle();

      expect(find.text('Nenhum cliente cadastrado'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Novo cliente'));
      await tester.pumpAndSettle();
      expect(find.byType(CustomerFormPage), findsOneWidget);
    });

    testWidgets('offline: "Novo cliente" habilitado', (tester) async {
      await pumpEmpty(tester, isOnline: false);
      await tester.pumpAndSettle();

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Novo cliente'),
      );
      expect(button.onPressed, isNotNull);
      expect(find.text('Cadastre o primeiro cliente.'), findsOneWidget);
      expect(find.byTooltip('Novo cliente'), findsOneWidget);
    });
  });
}
