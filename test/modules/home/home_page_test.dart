import 'package:field_orders/shared/session/session_status.dart';
import 'package:flutter/services.dart';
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
import 'package:field_orders/modules/customers/pages/customer_detail_page.dart';
import 'package:field_orders/modules/home/home_tab.dart';
import 'package:field_orders/modules/home/pages/home_page.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/modules/products/products_repository.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/modules/sync/sync_state.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/settings_dao.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';
import 'package:field_orders/shared/widgets/notice_banner.dart';

class MockSettingsDao extends Mock implements SettingsDao {}

class MockOrdersRepository extends Mock implements OrdersRepository {}

class MockCustomersRepository extends Mock implements CustomersRepository {}

class MockProductsRepository extends Mock implements ProductsRepository {}

class MockConnectivityService extends Mock implements ConnectivityService {}

class FakeSyncController extends SyncController {
  @override
  SyncState build() => const SyncState();
}

class FakeSessionController extends SessionController {
  FakeSessionController(this.initial);

  final SessionState initial;

  @override
  SessionState build() => initial;
}

void main() {
  const expiredMessage =
      'Sessão expirada. Você pode continuar criando pedidos, '
      'mas precisará fazer login para sincronizar.';

  final user = User(
    uuid: 'user-1',
    name: 'Bia',
    email: 'bia@example.com',
    type: UserType.seller,
    createdAt: DateTime(2026, 12, 2),
  );

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    AppTheme.code(Colors.black);
    await GoogleFonts.pendingFonts();
  });

  Future<void> pumpHome(
    WidgetTester tester, {
    required SessionStatus status,
    required bool isOnline,
    List<Customer> cachedCustomers = const [],
    SettingsDao? settings,
  }) {
    final settingsDao = settings ?? MockSettingsDao();
    when(() => settingsDao.read(any(), any())).thenAnswer((_) async => null);
    when(() => settingsDao.write(any(), any(), any())).thenAnswer((_) async {});

    // As abas montam as listas reais: repositórios vazios, sem rede nem SQLite.
    final orders = MockOrdersRepository();
    when(
      () => orders.fetchPage(
        ownerUserUuid: any(named: 'ownerUserUuid'),
        page: any(named: 'page'),
        status: any(named: 'status'),
        customerUuid: any(named: 'customerUuid'),
      ),
    ).thenAnswer((_) async => []);
    registerFallbackValue(() => true);
    when(
      () => orders.refresh(
        ownerUserUuid: any(named: 'ownerUserUuid'),
        page: any(named: 'page'),
        canContinue: any(named: 'canContinue'),
        customerUuid: any(named: 'customerUuid'),
      ),
    ).thenAnswer((_) async => true);
    final customers = MockCustomersRepository();
    when(
      () => customers.fetchPage(
        page: any(named: 'page'),
        search: any(named: 'search'),
      ),
    ).thenAnswer((_) async => cachedCustomers);
    when(
      () => customers.refresh(
        page: any(named: 'page'),
        search: any(named: 'search'),
      ),
    ).thenAnswer((_) async => true);
    final products = MockProductsRepository();
    when(
      () => products.fetchPage(
        page: any(named: 'page'),
        search: any(named: 'search'),
      ),
    ).thenAnswer((_) async => []);
    when(
      () => products.refresh(
        page: any(named: 'page'),
        search: any(named: 'search'),
      ),
    ).thenAnswer((_) async => true);

    final connectivity = MockConnectivityService();
    when(connectivity.isOnline).thenAnswer((_) async => isOnline);

    return tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionControllerProvider.overrideWith(
            () =>
                FakeSessionController(SessionState(status: status, user: user)),
          ),
          settingsDaoProvider.overrideWithValue(settingsDao),
          biometricAvailabilityProvider.overrideWith((ref) => false),
          isOnlineProvider.overrideWith((ref) => Stream.value(isOnline)),
          connectivityServiceProvider.overrideWithValue(connectivity),
          syncControllerProvider.overrideWith(FakeSyncController.new),
          ordersRepositoryProvider.overrideWithValue(orders),
          customersRepositoryProvider.overrideWithValue(customers),
          productsRepositoryProvider.overrideWithValue(products),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const HomePage()),
      ),
    );
  }

  testWidgets('mostra as quatro abas e abre o Perfil', (tester) async {
    await pumpHome(tester, status: SessionStatus.authenticated, isOnline: true);
    await tester.pumpAndSettle();

    final bar = find.byType(NavigationBar);
    for (final label in ['Pedidos', 'Clientes', 'Produtos', 'Perfil']) {
      expect(
        find.descendant(of: bar, matching: find.text(label)),
        findsOneWidget,
      );
    }
    expect(find.byType(NoticeBanner), findsNothing);

    await tester.tap(find.descendant(of: bar, matching: find.text('Perfil')));
    await tester.pumpAndSettle();
    expect(find.text('bia@example.com'), findsOneWidget);
  });

  testWidgets('"Ver pedidos" no detalhe abre Pedidos com o cliente (offline)', (
    tester,
  ) async {
    final customer = Customer(
      uuid: 'customer-1',
      name: 'Mercado Sol',
      document: '11222333000181',
      createdAt: DateTime(2026, 12, 1),
    );
    final settings = MockSettingsDao();
    await pumpHome(
      tester,
      status: SessionStatus.authenticated,
      isOnline: false,
      cachedCustomers: [customer],
      settings: settings,
    );
    await tester.pumpAndSettle();
    final bar = find.byType(NavigationBar);
    await tester.tap(find.descendant(of: bar, matching: find.text('Clientes')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mercado Sol'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver pedidos'));
    await tester.pumpAndSettle();

    expect(find.byType(CustomerDetailPage), findsNothing);
    expect(tester.widget<NavigationBar>(bar).selectedIndex, 0);
    expect(find.widgetWithText(AppBar, 'Pedidos'), findsOneWidget);
    expect(find.text('Mercado Sol'), findsWidgets);
    expect(find.text('Selecione um cliente para ver os pedidos'), findsNothing);
    // Mesmo caminho do picker: grava a preferência.
    verify(
      () => settings.write(
        user.uuid,
        SettingsKeys.lastCustomerUuid,
        'customer-1',
      ),
    ).called(1);
  });

  testWidgets('offline mostra aviso de conexão', (tester) async {
    await pumpHome(
      tester,
      status: SessionStatus.authenticated,
      isOnline: false,
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Você está offline'), findsOneWidget);
  });

  testWidgets('sessão expirada offline avisa sem "Entrar"', (tester) async {
    await pumpHome(
      tester,
      status: SessionStatus.expiredOffline,
      isOnline: false,
    );
    await tester.pumpAndSettle();

    expect(find.text(expiredMessage), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Entrar'), findsNothing);
  });

  testWidgets('sessão expirada com internet oferece "Entrar"', (tester) async {
    await pumpHome(
      tester,
      status: SessionStatus.expiredOffline,
      isOnline: true,
    );
    await tester.pumpAndSettle();

    expect(find.text(expiredMessage), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Entrar'), findsOneWidget);
  });

  // Regressão: com o teclado aberto o Scaffold da aba descontava o teclado
  // de novo, a lista sumia e o botão de criar subia para o topo.
  // Pedidos não tem mais busca; a regressão vale para toda aba com busca.
  testWidgets('teclado aberto mantém busca e "Novo cliente" na tela', (
    tester,
  ) async {
    const screen = Size(360, 640);
    const keyboard = 300.0;
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpHome(tester, status: SessionStatus.authenticated, isOnline: true);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Clientes'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(SearchBar).first);
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
    await tester.pumpAndSettle();

    const visible = Rect.fromLTRB(0, 0, 360, 640 - keyboard);
    for (final finder in [
      find.byType(SearchBar).first,
      find.byTooltip('Novo cliente'),
      // A lista continua com espaço abaixo da busca.
      find.text('Nenhum cliente cadastrado'),
    ]) {
      final rect = tester.getRect(finder);
      expect(visible.contains(rect.topLeft), isTrue, reason: '$rect');
      expect(visible.contains(rect.bottomRight), isTrue, reason: '$rect');
    }
    expect(tester.takeException(), isNull);
  });

  group('voltar na home', () {
    late List<String> platformCalls;

    setUp(() {
      platformCalls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            platformCalls.add(call.method);
            return null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    Future<void> pressBack(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    testWidgets('pergunta antes de sair e "Permanecer" mantém', (tester) async {
      await pumpHome(
        tester,
        status: SessionStatus.authenticated,
        isOnline: true,
      );
      await tester.pumpAndSettle();

      await pressBack(tester);
      expect(find.text('Sair do app?'), findsOneWidget);

      await tester.tap(find.text('Permanecer'));
      await tester.pumpAndSettle();
      expect(find.text('Sair do app?'), findsNothing);
      expect(find.byType(HomePage), findsOneWidget);
      expect(platformCalls, isNot(contains('SystemNavigator.pop')));
    });

    testWidgets('voltar repetido abre um diálogo só e o fecha', (tester) async {
      await pumpHome(
        tester,
        status: SessionStatus.authenticated,
        isOnline: true,
      );
      await tester.pumpAndSettle();

      // Toques rápidos alternam abrir/fechar; nunca empilham diálogos.
      for (var i = 0; i < 3; i++) {
        await tester.binding.handlePopRoute();
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      // Voltar com o diálogo aberto fecha o diálogo e permanece.
      await pressBack(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(HomePage), findsOneWidget);
      expect(platformCalls, isNot(contains('SystemNavigator.pop')));
    });

    testWidgets('"Sair" fecha o app', (tester) async {
      await pumpHome(
        tester,
        status: SessionStatus.authenticated,
        isOnline: true,
      );
      await tester.pumpAndSettle();

      await pressBack(tester);
      await tester.tap(find.text('Sair'));
      await tester.pumpAndSettle();
      expect(platformCalls, contains('SystemNavigator.pop'));
    });

    testWidgets('fora de Pedidos, voltar leva à aba Pedidos', (tester) async {
      await pumpHome(
        tester,
        status: SessionStatus.authenticated,
        isOnline: true,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perfil'));
      await tester.pumpAndSettle();

      await pressBack(tester);
      expect(find.text('Sair do app?'), findsNothing);
      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.selectedIndex, HomeTab.orders.index);
    });
  });
}
