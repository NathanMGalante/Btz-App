import 'package:field_orders/shared/session/session_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_rule_exception.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/modules/orders/pages/order_detail_page.dart';
import 'package:field_orders/modules/orders/widgets/order_status_pill.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/modules/sync/sync_state.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/widgets/section_box.dart';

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

  // ignore: use_setters_to_change_properties
  void emit(SyncState next) => state = next;
}

void main() {
  User userOf(UserType type) => User(
    uuid: 'user-1',
    name: 'Bia',
    email: 'bia@example.com',
    type: type,
    createdAt: DateTime(2026, 12, 2),
  );

  // Sem uuid do servidor: o detalhe lê só o cache, sem rede.
  Order orderOf(OrderStatus status, SyncStatus syncStatus) => Order(
    localId: 1,
    status: status,
    customerUuid: 'customer-1',
    customerName: 'Mercado Bom Preço',
    sellerUuid: 'user-1',
    total: 50.85,
    createdAt: DateTime(2026, 12, 3),
    updatedAt: DateTime(2026, 12, 3),
    syncStatus: syncStatus,
  );

  late MockOrdersRepository repository;

  setUpAll(() async {
    registerFallbackValue(userOf(UserType.seller));
    registerFallbackValue(OrderStatus.draft);
    await initializeDateFormatting('pt_BR');
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    await GoogleFonts.pendingFonts();
  });

  setUp(() => repository = MockOrdersRepository());

  Future<ProviderContainer> pumpDetail(
    WidgetTester tester,
    UserType type,
  ) async {
    final container = ProviderContainer(
      overrides: [
        sessionControllerProvider.overrideWith(
          () => FakeSessionController(
            SessionState(
              status: SessionStatus.authenticated,
              user: userOf(type),
            ),
          ),
        ),
        syncControllerProvider.overrideWith(FakeSyncController.new),
        ordersRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const OrderDetailPage(localId: 1),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  void stubOrder(Order order) => when(
    () => repository.findOrder(1, ownerUserUuid: any(named: 'ownerUserUuid')),
  ).thenAnswer((_) async => order);

  // Rótulo da pílula (a linha do tempo repete os nomes das etapas).
  Finder pillText(String label) => find.descendant(
    of: find.byType(OrderStatusPill),
    matching: find.text(label),
  );

  const actions = ['Enviar pedido', 'Faturar pedido', 'Resolver conflito'];

  testWidgets('fim do sync relê o pedido e troca o chip', (tester) async {
    var order = orderOf(OrderStatus.draft, SyncStatus.pending);
    when(
      () => repository.findOrder(1, ownerUserUuid: any(named: 'ownerUserUuid')),
    ).thenAnswer((_) async => order);
    final container = await pumpDetail(tester, UserType.seller);
    expect(find.text('Aguardando envio'), findsOneWidget);

    order = orderOf(OrderStatus.sent, SyncStatus.synced);
    final sync =
        container.read(syncControllerProvider.notifier) as FakeSyncController;
    sync.emit(const SyncState(isOnline: true, isSyncing: true));
    await tester.pump();
    sync.emit(const SyncState(isOnline: true));
    await tester.pumpAndSettle();

    expect(find.text('Aguardando envio'), findsNothing);
    expect(find.text('Sincronizado'), findsOneWidget);
    expect(pillText('Enviado'), findsOneWidget);
  });

  group('ação de status: só a permitida ao perfil', () {
    final cases = [
      (UserType.seller, OrderStatus.draft, SyncStatus.synced, 'Enviar pedido'),
      (UserType.seller, OrderStatus.sent, SyncStatus.synced, null),
      (UserType.admin, OrderStatus.sent, SyncStatus.synced, 'Faturar pedido'),
      (UserType.admin, OrderStatus.invoiced, SyncStatus.synced, null),
      (
        UserType.seller,
        OrderStatus.draft,
        SyncStatus.conflict,
        'Resolver conflito',
      ),
    ];
    for (final (type, status, sync, action) in cases) {
      testWidgets('${type.name} + ${status.name} + ${sync.name} → $action', (
        tester,
      ) async {
        stubOrder(orderOf(status, sync));
        await pumpDetail(tester, type);

        for (final label in actions) {
          expect(
            find.text(label),
            label == action ? findsOneWidget : findsNothing,
          );
        }
        expect(find.text('Mudar status'), findsNothing);
        expect(find.text(Order.onlyAdminInvoicesMessage), findsNothing);
      });
    }
  });

  testWidgets('enviar confirma e grava o status', (tester) async {
    stubOrder(orderOf(OrderStatus.draft, SyncStatus.synced));
    when(
      () => repository.changeStatus(
        user: any(named: 'user'),
        localId: 1,
        status: OrderStatus.sent,
      ),
    ).thenAnswer((_) async {});
    await pumpDetail(tester, UserType.seller);

    await tester.tap(find.text('Enviar pedido'));
    await tester.pumpAndSettle();
    expect(find.text('Enviar pedido?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Enviar'));
    await tester.pumpAndSettle();

    verify(
      () => repository.changeStatus(
        user: any(named: 'user'),
        localId: 1,
        status: OrderStatus.sent,
      ),
    ).called(1);
  });

  testWidgets('cancelar o envio não grava', (tester) async {
    stubOrder(orderOf(OrderStatus.draft, SyncStatus.synced));
    await pumpDetail(tester, UserType.seller);

    await tester.tap(find.text('Enviar pedido'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    verifyNever(
      () => repository.changeStatus(
        user: any(named: 'user'),
        localId: any(named: 'localId'),
        status: any(named: 'status'),
      ),
    );
  });

  testWidgets('seções em containers: cliente, itens e informações', (
    tester,
  ) async {
    stubOrder(
      orderOf(
        OrderStatus.draft,
        SyncStatus.synced,
      ).copyWith(notes: 'Entregar pela manhã'),
    );
    await pumpDetail(tester, UserType.seller);

    for (final title in ['Cliente', 'Itens', 'Informações']) {
      expect(
        find.ancestor(of: find.text(title), matching: find.byType(SectionBox)),
        findsOneWidget,
      );
    }
    expect(find.text('Entregar pela manhã'), findsOneWidget);
    expect(find.text('0 itens'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == 'Etapa atual: Rascunho',
      ),
      findsOneWidget,
    );
  });

  group('status exibido segue a regra do card', () {
    final cases = [
      (OrderStatus.draft, SyncStatus.synced, 'Rascunho'),
      (OrderStatus.draft, SyncStatus.pending, 'Rascunho'),
      (OrderStatus.sent, SyncStatus.synced, 'Enviado'),
      (OrderStatus.invoiced, SyncStatus.synced, 'Faturado'),
    ];
    for (final (status, sync, label) in cases) {
      testWidgets('${status.name} + ${sync.name} → $label', (tester) async {
        when(
          () => repository.findOrder(
            1,
            ownerUserUuid: any(named: 'ownerUserUuid'),
          ),
        ).thenAnswer((_) async => orderOf(status, sync));
        await pumpDetail(tester, UserType.admin);

        expect(pillText(label), findsOneWidget);
        expect(
          find.text('Aguardando envio'),
          sync == SyncStatus.pending ? findsOneWidget : findsNothing,
        );
        expect(find.text('Pendente'), findsNothing);
      });
    }

    testWidgets('conflito mostra "Conflito" no topo', (tester) async {
      stubOrder(orderOf(OrderStatus.draft, SyncStatus.conflict));
      await pumpDetail(tester, UserType.seller);
      expect(find.text('Conflito'), findsOneWidget);
    });
  });

  group('excluir', () {
    testWidgets('rascunho: confirma, exclui e avisa', (tester) async {
      when(
        () =>
            repository.findOrder(1, ownerUserUuid: any(named: 'ownerUserUuid')),
      ).thenAnswer((_) async => orderOf(OrderStatus.draft, SyncStatus.pending));
      when(() => repository.delete(user: any(named: 'user'), localId: 1))
          .thenAnswer((_) async {});
      await pumpDetail(tester, UserType.seller);

      await tester.tap(find.byTooltip('Excluir pedido'));
      await tester.pumpAndSettle();
      expect(find.text('Excluir pedido?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Excluir'));
      await tester.pumpAndSettle();

      verify(() => repository.delete(user: any(named: 'user'), localId: 1))
          .called(1);
    });

    testWidgets('cancelar não exclui', (tester) async {
      when(
        () =>
            repository.findOrder(1, ownerUserUuid: any(named: 'ownerUserUuid')),
      ).thenAnswer((_) async => orderOf(OrderStatus.draft, SyncStatus.pending));
      await pumpDetail(tester, UserType.seller);

      await tester.tap(find.byTooltip('Excluir pedido'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      verifyNever(
        () => repository.delete(
          user: any(named: 'user'),
          localId: any(named: 'localId'),
        ),
      );
      expect(find.byType(OrderDetailPage), findsOneWidget);
    });

    testWidgets('regra violada vira SnackBar e libera o botão', (tester) async {
      when(
        () =>
            repository.findOrder(1, ownerUserUuid: any(named: 'ownerUserUuid')),
      ).thenAnswer((_) async => orderOf(OrderStatus.draft, SyncStatus.pending));
      when(() => repository.delete(user: any(named: 'user'), localId: 1))
          .thenThrow(
            const OrderRuleException(OrdersRepository.onlyDraftDeletesMessage),
          );
      await pumpDetail(tester, UserType.seller);

      await tester.tap(find.byTooltip('Excluir pedido'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Excluir'));
      await tester.pumpAndSettle();

      expect(
        find.text(OrdersRepository.onlyDraftDeletesMessage),
        findsOneWidget,
      );
      final button = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.delete_outline),
      );
      expect(button.onPressed, isNotNull);
    });

    testWidgets('enviado não mostra Excluir', (tester) async {
      when(
        () =>
            repository.findOrder(1, ownerUserUuid: any(named: 'ownerUserUuid')),
      ).thenAnswer((_) async => orderOf(OrderStatus.sent, SyncStatus.synced));
      await pumpDetail(tester, UserType.admin);

      expect(find.byTooltip('Excluir pedido'), findsNothing);
    });
  });
}
