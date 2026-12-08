import 'package:field_orders/shared/session/session_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/products/products_repository.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/models/product_unit.dart';
import 'package:field_orders/modules/products/pages/product_detail_page.dart';
import 'package:field_orders/modules/products/pages/product_form_page.dart';
import 'package:field_orders/modules/products/pages/products_page.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/modules/sync/sync_state.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';

class MockProductsRepository extends Mock implements ProductsRepository {}

class MockConnectivityService extends Mock implements ConnectivityService {}

class FakeSessionController extends SessionController {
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

class FakeSyncController extends SyncController {
  @override
  SyncState build() => const SyncState();
}

void main() {
  final product = Product(
    uuid: 'product-1',
    sku: 'CAF-500',
    name: 'Café Torrado 500 g',
    unit: ProductUnit.kg,
    price: 18.90,
    isActive: false,
    createdAt: DateTime(2026, 12, 3),
  );

  setUpAll(() async {
    registerFallbackValue(product);
    await initializeDateFormatting('pt_BR');
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    AppTheme.code(Colors.black);
    // SKU do detalhe: mono no tamanho do bodyLarge.
    AppTheme.codeOf(AppTheme.light.textTheme.bodyLarge);
    await GoogleFonts.pendingFonts();
  });

  testWidgets('tocar no card abre as informações, sem campos editáveis', (
    tester,
  ) async {
    final repository = MockProductsRepository();
    final connectivity = MockConnectivityService();
    when(connectivity.isOnline).thenAnswer((_) async => false);
    when(
      () => repository.fetchPage(
        page: any(named: 'page'),
        search: '',
      ),
    ).thenAnswer((_) async => [product]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncControllerProvider.overrideWith(FakeSyncController.new),
          productsRepositoryProvider.overrideWithValue(repository),
          connectivityServiceProvider.overrideWithValue(connectivity),
          isOnlineProvider.overrideWith((ref) => Stream.value(true)),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const ProductsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(product.name));
    await tester.pumpAndSettle();

    expect(find.byType(ProductDetailPage), findsOneWidget);
    expect(find.byType(ProductFormPage), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('Quilograma (KG)'), findsOneWidget);
    expect(find.text('R\$ 18,90'), findsOneWidget);
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Produto ativo'),
          )
          .value,
      isFalse,
    );
  });

  testWidgets('Editar abre o formulário e salvar mostra os dados novos', (
    tester,
  ) async {
    final repository = MockProductsRepository();
    final connectivity = MockConnectivityService();
    when(connectivity.isOnline).thenAnswer((_) async => true);
    when(
      () => repository.save(
        any(),
        isNew: false,
        isOnline: true,
        ownerUserUuid: 'user-1',
      ),
    ).thenAnswer((_) async => null);
    when(() => repository.findByUuid('product-1', sku: any(named: 'sku')))
        .thenAnswer((_) async => null);
    var savedCount = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncControllerProvider.overrideWith(FakeSyncController.new),
          productsRepositoryProvider.overrideWithValue(repository),
          connectivityServiceProvider.overrideWithValue(connectivity),
          sessionControllerProvider.overrideWith(FakeSessionController.new),
          isOnlineProvider.overrideWith((ref) => Stream.value(true)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: ProductDetailPage(
            product: product,
            onSaved: () => savedCount++,
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Editar produto'));
    await tester.pumpAndSettle();
    expect(find.byType(ProductFormPage), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nome'),
      'Café Novo 500 g',
    );
    await tester.ensureVisible(find.text('Salvar'));
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(find.byType(ProductFormPage), findsNothing);
    expect(find.text('Café Novo 500 g'), findsOneWidget);
    expect(savedCount, 1);
  });

  Future<MockProductsRepository> pumpEditable(WidgetTester tester) async {
    final repository = MockProductsRepository();
    final connectivity = MockConnectivityService();
    when(connectivity.isOnline).thenAnswer((_) async => false);
    when(
      () => repository.save(
        any(),
        isNew: false,
        isOnline: false,
        ownerUserUuid: 'user-1',
      ),
    ).thenAnswer((_) async => null);
    when(() => repository.findByUuid('product-1', sku: any(named: 'sku')))
        .thenAnswer((_) async => null);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncControllerProvider.overrideWith(FakeSyncController.new),
          productsRepositoryProvider.overrideWithValue(repository),
          connectivityServiceProvider.overrideWithValue(connectivity),
          sessionControllerProvider.overrideWith(FakeSessionController.new),
          isOnlineProvider.overrideWith((ref) => Stream.value(false)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: ProductDetailPage(product: product),
        ),
      ),
    );
    await tester.pump();
    return repository;
  }

  testWidgets('editar sem mudança fecha sem salvar', (tester) async {
    final repository = await pumpEditable(tester);

    await tester.tap(find.byTooltip('Editar produto'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Salvar'));
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(find.byType(ProductFormPage), findsNothing);
    verifyNever(
      () => repository.save(
        any(),
        isNew: any(named: 'isNew'),
        isOnline: any(named: 'isOnline'),
        ownerUserUuid: any(named: 'ownerUserUuid'),
      ),
    );
  });

  testWidgets('switch "Produto ativo" no detalhe ativa offline', (
    tester,
  ) async {
    final repository = await pumpEditable(tester);

    await tester.tap(find.widgetWithText(SwitchListTile, 'Produto ativo'));
    await tester.pumpAndSettle();

    final saved =
        verify(
              () => repository.save(
                captureAny(),
                isNew: false,
                isOnline: false,
                ownerUserUuid: 'user-1',
              ),
            ).captured.single
            as Product;
    expect(saved.isActive, isTrue);
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Produto ativo'),
          )
          .value,
      isTrue,
    );
  });

  testWidgets('offline: Editar habilitado e indicador no topo', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncControllerProvider.overrideWith(FakeSyncController.new),
          isOnlineProvider.overrideWith((ref) => Stream.value(false)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: ProductDetailPage(product: product),
        ),
      ),
    );
    await tester.pump();

    final button = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.edit_outlined),
    );
    expect(button.onPressed, isNotNull);
    expect(find.byTooltip('Editar produto'), findsOneWidget);
    expect(find.text('Sincronizado'), findsOneWidget);
  });

  testWidgets('erro: motivo e "Corrigir" no detalhe', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncControllerProvider.overrideWith(FakeSyncController.new),
          isOnlineProvider.overrideWith((ref) => Stream.value(false)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: ProductDetailPage(
            product: Product(
              uuid: product.uuid,
              sku: product.sku,
              name: product.name,
              unit: product.unit,
              price: product.price,
              isActive: true,
              createdAt: product.createdAt,
              syncStatus: SyncStatus.rejected,
              conflictReason: 'Preço inválido',
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Erro'), findsOneWidget);
    expect(find.text('Erro: Preço inválido'), findsOneWidget);
    expect(find.text('Corrigir'), findsOneWidget);
    expect(find.text('Usar o do servidor'), findsNothing);
  });

  testWidgets('conflito: compara e "Usar o do servidor" chama o repositório', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 3200);
    addTearDown(tester.view.reset);
    final repository = MockProductsRepository();
    final mine = Product(
      uuid: 'local-1',
      sku: product.sku,
      name: product.name,
      unit: product.unit,
      price: 20,
      isActive: false,
      createdAt: product.createdAt,
      syncStatus: SyncStatus.conflict,
      conflictReason: 'SKU já cadastrado',
      serverSnapshot: product,
    );
    when(() => repository.useServerVersion(mine)).thenAnswer((_) async {});
    when(() => repository.findByUuid(any(), sku: any(named: 'sku')))
        .thenAnswer((_) async => product);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncControllerProvider.overrideWith(FakeSyncController.new),
          isOnlineProvider.overrideWith((ref) => Stream.value(false)),
          productsRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: ProductDetailPage(product: mine),
        ),
      ),
    );
    await tester.pump();

    // Só o preço difere.
    Finder diffMark(String label) => find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.label == '$label diferente entre as versões',
    );
    expect(diffMark('Preço'), findsNWidgets(2));
    expect(diffMark('SKU'), findsNothing);

    await tester.tap(find.text('Usar o do servidor'));
    await tester.pumpAndSettle();
    verify(() => repository.useServerVersion(mine)).called(1);
  });

  group('excluir', () {
    // Abre o detalhe por cima de uma tela para provar a volta.
    Future<MockProductsRepository> pumpDetail(
      WidgetTester tester, {
      required bool isOnline,
      VoidCallback? onSaved,
    }) async {
      final repository = MockProductsRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            syncControllerProvider.overrideWith(FakeSyncController.new),
            productsRepositoryProvider.overrideWithValue(repository),
            sessionControllerProvider.overrideWith(FakeSessionController.new),
            isOnlineProvider.overrideWith((ref) => Stream.value(isOnline)),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            // Scaffold embaixo: a SnackBar aparece depois da volta.
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          ProductDetailPage(product: product, onSaved: onSaved),
                    ),
                  ),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      return repository;
    }

    testWidgets('isOnline: confirma, exclui e volta recarregando', (
      tester,
    ) async {
      var savedCount = 0;
      final repository = await pumpDetail(
        tester,
        isOnline: true,
        onSaved: () => savedCount++,
      );
      when(() => repository.delete('product-1', ownerUserUuid: 'user-1'))
          .thenAnswer((_) async {});

      await tester.tap(find.byTooltip('Excluir produto'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Pedidos antigos mantêm'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Excluir'));
      await tester.pumpAndSettle();

      verify(() => repository.delete('product-1', ownerUserUuid: 'user-1'))
          .called(1);
      expect(savedCount, 1);
      expect(find.byType(ProductDetailPage), findsNothing);
      expect(find.text('Produto excluído.'), findsOneWidget);
    });

    testWidgets('cancelar não exclui', (tester) async {
      final repository = await pumpDetail(tester, isOnline: true);

      await tester.tap(find.byTooltip('Excluir produto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      verifyNever(
        () => repository.delete(
          any(),
          ownerUserUuid: any(named: 'ownerUserUuid'),
        ),
      );
      expect(find.byType(ProductDetailPage), findsOneWidget);
    });

    testWidgets('offline: Excluir habilitado', (tester) async {
      await pumpDetail(tester, isOnline: false);

      final button = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.delete_outline),
      );
      expect(button.onPressed, isNotNull);
      expect(find.byTooltip('Excluir produto'), findsOneWidget);
    });
  });

  group('lista vazia', () {
    Future<void> pumpEmpty(WidgetTester tester, {required bool isOnline}) {
      final repository = MockProductsRepository();
      final connectivity = MockConnectivityService();
      when(connectivity.isOnline).thenAnswer((_) async => false);
      when(
        () => repository.fetchPage(
          page: any(named: 'page'),
          search: any(named: 'search'),
        ),
      ).thenAnswer((_) async => []);
      return tester.pumpWidget(
        ProviderScope(
          overrides: [
            syncControllerProvider.overrideWith(FakeSyncController.new),
            productsRepositoryProvider.overrideWithValue(repository),
            connectivityServiceProvider.overrideWithValue(connectivity),
            isOnlineProvider.overrideWith((ref) => Stream.value(isOnline)),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const ProductsPage()),
        ),
      );
    }

    testWidgets('isOnline: "Novo produto" no centro abre o formulário', (
      tester,
    ) async {
      await pumpEmpty(tester, isOnline: true);
      await tester.pumpAndSettle();

      expect(find.text('Nenhum produto cadastrado'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Novo produto'));
      await tester.pumpAndSettle();
      expect(find.byType(ProductFormPage), findsOneWidget);
    });

    testWidgets('offline: "Novo produto" habilitado', (tester) async {
      await pumpEmpty(tester, isOnline: false);
      await tester.pumpAndSettle();

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Novo produto'),
      );
      expect(button.onPressed, isNotNull);
      expect(find.text('Cadastre o primeiro produto.'), findsOneWidget);
    });

    testWidgets('busca sem resultado não oferece cadastro', (tester) async {
      await pumpEmpty(tester, isOnline: true);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'xyz');
      await tester.pump(AppDurations.searchDebounce);
      await tester.pumpAndSettle();

      expect(find.text("Nada encontrado para 'xyz'"), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Novo produto'), findsNothing);
    });
  });
}
