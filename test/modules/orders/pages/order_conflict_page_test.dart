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
import 'package:field_orders/modules/orders/models/order_item.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/modules/orders/pages/order_conflict_page.dart';
import 'package:field_orders/modules/orders/pages/order_form_page.dart';
import 'package:field_orders/modules/products/products_repository.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:field_orders/shared/theme/app_theme.dart';

class MockOrdersRepository extends Mock implements OrdersRepository {}

class MockCustomersRepository extends Mock implements CustomersRepository {}

class MockProductsRepository extends Mock implements ProductsRepository {}

class _SignedInSession extends SessionController {
  @override
  SessionState build() => SessionState(
    status: SessionStatus.authenticated,
    user: User(
      uuid: 'user-1',
      name: 'Bia',
      email: 'bia@example.com',
      type: UserType.seller,
      createdAt: DateTime(2026, 12, 2),
    ),
  );
}

void main() {
  final serverOrder = Order(
    serverUuid: 'order-1',
    status: OrderStatus.sent,
    customerUuid: 'customer-1',
    customerName: 'Mercado Bom Preço',
    total: 50.85,
    version: 2,
    createdAt: DateTime(2026, 12, 3),
    updatedAt: DateTime(2026, 12, 3),
  );

  late MockOrdersRepository repository;
  late MockCustomersRepository customers;
  late MockProductsRepository products;

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    // Formulário do "Editar e reenviar" usa a fonte de código.
    AppTheme.code(Colors.black);
    await GoogleFonts.pendingFonts();
    registerFallbackValue(serverOrder);
  });

  setUp(() {
    repository = MockOrdersRepository();
    customers = MockCustomersRepository();
    products = MockProductsRepository();
  });

  // Tela alta: as duas versões cabem sem rolar.
  Future<void> pumpConflict(
    WidgetTester tester,
    Order order, {
    bool isDeletion = false,
  }) {
    tester.view.physicalSize = const Size(1080, 3200);
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      ProviderScope(
        overrides: [
          ordersRepositoryProvider.overrideWithValue(repository),
          customersRepositoryProvider.overrideWithValue(customers),
          productsRepositoryProvider.overrideWithValue(products),
          sessionControllerProvider.overrideWith(_SignedInSession.new),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: OrderConflictPage(order: order, isDeletion: isDeletion),
        ),
      ),
    );
  }

  // Linha marcada como diferente (label do Semantics em _FieldRow).
  Finder diffMark(String label) => find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        widget.properties.label == '$label diferente entre as versões',
  );

  testWidgets('conflito de status mostra o motivo e marca o Status', (
    tester,
  ) async {
    final mine = Order(
      localId: 1,
      serverUuid: 'order-1',
      status: OrderStatus.invoiced,
      customerUuid: 'customer-1',
      customerName: 'Mercado Bom Preço',
      total: 50.85,
      version: 1,
      createdAt: DateTime(2026, 12, 3),
      updatedAt: DateTime(2026, 12, 3),
      syncStatus: SyncStatus.conflict,
      serverSnapshot: serverOrder,
      conflictReason: 'Transição não permitida',
    );

    await pumpConflict(tester, mine);
    await tester.pumpAndSettle();

    expect(find.text('Transição não permitida'), findsOneWidget);
    expect(find.text('Versão do servidor'), findsOneWidget);
    expect(find.text('Faturado'), findsOneWidget);
    expect(find.text('Enviado'), findsOneWidget);
    // Status marcado nas duas versões; demais campos iguais.
    expect(diffMark('Status'), findsNWidgets(2));
    expect(diffMark('Cliente'), findsNothing);
    expect(find.text('Usar a do servidor'), findsOneWidget);
    expect(find.text('Descartar pedido'), findsNothing);
  });

  testWidgets('exclusão em conflito explica excluir ou manter o pedido', (
    tester,
  ) async {
    final mine = Order(
      localId: 3,
      serverUuid: 'order-1',
      status: OrderStatus.draft,
      customerUuid: 'customer-1',
      customerName: 'Mercado Bom Preço',
      total: 50.85,
      version: 1,
      createdAt: DateTime(2026, 12, 3),
      updatedAt: DateTime(2026, 12, 3),
      syncStatus: SyncStatus.conflict,
      serverSnapshot: serverOrder,
    );
    when(
      () => repository.resolveKeepMine(
        any(),
        ownerUserUuid: any(named: 'ownerUserUuid'),
      ),
    ).thenAnswer((_) async {});

    await pumpConflict(tester, mine, isDeletion: true);
    await tester.pumpAndSettle();

    expect(find.textContaining('Você excluiu este pedido'), findsOneWidget);
    expect(find.text('Manter o pedido'), findsOneWidget);
    expect(find.text('Manter a minha'), findsNothing);
    expect(find.text('Usar a do servidor'), findsNothing);

    // "Excluir mesmo assim" é o "Manter a minha": reenvia o DELETE.
    await tester.tap(find.text('Excluir mesmo assim'));
    await tester.pumpAndSettle();
    verify(
      () => repository.resolveKeepMine(
        mine,
        ownerUserUuid: any(named: 'ownerUserUuid'),
      ),
    ).called(1);
  });

  testWidgets('"Editar e reenviar" abre o formulário com a minha versão', (
    tester,
  ) async {
    const item = OrderItem(
      productUuid: 'product-1',
      productName: 'Café 500g',
      quantity: 2,
      unitPrice: 10.00,
      position: 1,
    );
    final mine = Order(
      localId: 6,
      serverUuid: 'order-1',
      status: OrderStatus.draft,
      customerUuid: 'customer-1',
      customerName: 'Mercado Bom Preço',
      notes: 'Entregar cedo',
      total: 20,
      version: 1,
      createdAt: DateTime(2026, 12, 3),
      updatedAt: DateTime(2026, 12, 3),
      syncStatus: SyncStatus.conflict,
      items: const [item],
      // Servidor ainda em rascunho: editar é permitido.
      serverSnapshot: Order(
        serverUuid: 'order-1',
        status: OrderStatus.draft,
        customerUuid: 'customer-1',
        customerName: 'Mercado Bom Preço',
        total: 20,
        version: 2,
        createdAt: DateTime(2026, 12, 3),
        updatedAt: DateTime(2026, 12, 4),
        items: const [item],
      ),
    );

    when(() => products.findByUuids({'product-1'})).thenAnswer((_) async => {});

    await pumpConflict(tester, mine);
    await tester.pumpAndSettle();

    // Só a observação difere.
    expect(diffMark('Observação'), findsNWidgets(2));
    expect(diffMark('Itens'), findsNothing);

    await tester.tap(find.text('Editar e reenviar'));
    await tester.pumpAndSettle();

    final form = tester.widget<OrderFormPage>(find.byType(OrderFormPage));
    expect(form.order, same(mine));
  });

  testWidgets('servidor já enviado: sem "Editar e reenviar"', (tester) async {
    final mine = Order(
      localId: 7,
      serverUuid: 'order-1',
      status: OrderStatus.draft,
      customerUuid: 'customer-1',
      customerName: 'Mercado Bom Preço',
      total: 50.85,
      version: 1,
      createdAt: DateTime(2026, 12, 3),
      updatedAt: DateTime(2026, 12, 3),
      syncStatus: SyncStatus.conflict,
      serverSnapshot: serverOrder,
    );

    await pumpConflict(tester, mine);
    await tester.pumpAndSettle();

    expect(find.text('Editar e reenviar'), findsNothing);
  });
}
