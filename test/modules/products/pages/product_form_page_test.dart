import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/models/product_unit.dart';
import 'package:field_orders/modules/products/pages/product_form_page.dart';
import 'package:field_orders/modules/products/products_controller.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';
import 'package:field_orders/shared/utils/validators.dart';

/// Controller que devolve [result] sem tocar repositório nem sessão.
class _FakeProductsController extends ProductsController {
  _FakeProductsController(this.result);

  final Map<String, String>? result;

  @override
  Future<Map<String, String>?> save(
    Product product, {
    required bool isNew,
  }) async => result;
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    await GoogleFonts.pendingFonts();
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [isOnlineProvider.overrideWith((ref) => Stream.value(true))],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const ProductFormPage(),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('nome e unidade não mostram erro de SKU e preço', (tester) async {
    await pumpPage(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nome'),
      'Café 500 g',
    );
    await tester.tap(find.byType(DropdownMenu<ProductUnit>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('UN — Unidade').last);
    await tester.pumpAndSettle();

    expect(find.text(Validators.requiredMessage), findsNothing);
    expect(find.textContaining('Preço mínimo'), findsNothing);
    expect(find.textContaining('Sugestão: '), findsOneWidget);
  });

  testWidgets('salvar vazio mostra erro e mantém a sugestão de SKU', (
    tester,
  ) async {
    await pumpPage(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nome'),
      'Café 500 g',
    );
    await tester.tap(find.byType(DropdownMenu<ProductUnit>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('UN — Unidade').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Salvar'));
    await tester.tap(find.text('Salvar'));
    await tester.pump();

    expect(find.text(Validators.requiredMessage), findsWidgets);
    expect(find.textContaining('Sugestão: '), findsOneWidget);
    expect(find.text('Usar sugestão'), findsOneWidget);
  });

  /// Abre o formulário por cima de uma tela, preenche válido e salva.
  Future<void> fillAndSave(
    WidgetTester tester,
    Map<String, String>? result,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isOnlineProvider.overrideWith((ref) => Stream.value(true)),
          productsControllerProvider.overrideWith(
            () => _FakeProductsController(result),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ProductFormPage(),
                ),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nome'),
      'Café 500 g',
    );
    await tester.tap(find.byType(DropdownMenu<ProductUnit>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('UN — Unidade').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'SKU'), 'CAF500');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Preço (R\$)'),
      '1000',
    );
    await tester.ensureVisible(find.text('Salvar'));
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
  }

  testWidgets('SKU duplicado mostra erro no campo e mantém o formulário', (
    tester,
  ) async {
    await fillAndSave(tester, {'sku': 'Já existe produto com este SKU.'});

    expect(find.byType(ProductFormPage), findsOneWidget);
    final sku = find.widgetWithText(TextFormField, 'SKU');
    expect(
      find.descendant(
        of: sku,
        matching: find.text('Já existe produto com este SKU.'),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<EditableText>(
            find.descendant(of: sku, matching: find.byType(EditableText)),
          )
          .focusNode
          .hasFocus,
      isTrue,
    );
  });

  testWidgets('salvar com sucesso fecha o formulário', (tester) async {
    await fillAndSave(tester, null);

    expect(find.byType(ProductFormPage), findsNothing);
  });
}
