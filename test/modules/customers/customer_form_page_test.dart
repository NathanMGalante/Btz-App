import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/customers/customers_controller.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/customers/pages/customer_form_page.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';
import 'package:field_orders/shared/utils/validators.dart';

/// Controller que devolve [result] sem tocar repositório nem sessão.
class _FakeCustomersController extends CustomersController {
  _FakeCustomersController(this.result);

  final Map<String, String>? result;

  @override
  Future<Map<String, String>?> save(
    Customer customer, {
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
          home: const CustomerFormPage(),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('razão social não mostra erro nos outros campos', (tester) async {
    await pumpPage(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Razão social'),
      'Mercado Bom Preço',
    );
    await tester.pump();

    expect(find.text(Validators.requiredMessage), findsNothing);
  });

  testWidgets('salvar vazio mostra os erros', (tester) async {
    await pumpPage(tester);
    await tester.ensureVisible(find.text('Salvar'));
    await tester.tap(find.text('Salvar'));
    await tester.pump();

    expect(find.text(Validators.requiredMessage), findsWidgets);
  });

  testWidgets('menu de UF respeita a altura máxima do tema', (tester) async {
    await pumpPage(tester);
    final dropdown = find.byType(DropdownMenu<String>);
    await tester.ensureVisible(dropdown);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();

    final menuList = find.ancestor(
      of: find.widgetWithText(MenuItemButton, 'SP'),
      matching: find.byType(SingleChildScrollView),
    );
    expect(
      tester.getSize(menuList.first).height,
      lessThanOrEqualTo(AppSizes.dropdownMenuMaxHeight),
    );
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
          customersControllerProvider.overrideWith(
            () => _FakeCustomersController(result),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const CustomerFormPage(),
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
      find.widgetWithText(TextFormField, 'Razão social'),
      'Mercado Bom Preço',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'CNPJ'),
      '11222333000181',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Cidade'),
      'Campinas',
    );
    final dropdown = find.byType(DropdownMenu<String>);
    await tester.ensureVisible(dropdown);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    final sp = find.widgetWithText(MenuItemButton, 'SP');
    await tester.ensureVisible(sp);
    await tester.pumpAndSettle();
    await tester.tap(sp);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Salvar'));
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
  }

  testWidgets('CNPJ duplicado mostra erro no campo e mantém o formulário', (
    tester,
  ) async {
    await fillAndSave(tester, {
      'document': 'Já existe cliente com este CNPJ.',
      'other': 'Erro geral.',
    });

    expect(find.byType(CustomerFormPage), findsOneWidget);
    final cnpj = find.widgetWithText(TextFormField, 'CNPJ');
    expect(
      find.descendant(
        of: cnpj,
        matching: find.text('Já existe cliente com este CNPJ.'),
      ),
      findsOneWidget,
    );
    expect(find.text('Erro geral.'), findsOneWidget);
    expect(
      tester
          .widget<EditableText>(
            find.descendant(of: cnpj, matching: find.byType(EditableText)),
          )
          .focusNode
          .hasFocus,
      isTrue,
    );

    // Editar o campo limpa o erro do servidor.
    await tester.enterText(cnpj, '11222333000182');
    await tester.pump();
    expect(find.text('Já existe cliente com este CNPJ.'), findsNothing);
  });

  testWidgets('salvar com sucesso fecha o formulário', (tester) async {
    await fillAndSave(tester, null);

    expect(find.byType(CustomerFormPage), findsNothing);
  });

  testWidgets('edição sem mudança fecha sem salvar', (tester) async {
    final controller = _CountingCustomersController();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [customersControllerProvider.overrideWith(() => controller)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push<Customer>(
                MaterialPageRoute(
                  builder: (_) => CustomerFormPage(
                    customer: Customer(
                      uuid: 'customer-1',
                      name: 'Mercado Bom Preço',
                      document: '11222333000181',
                      city: 'Campinas',
                      state: 'SP',
                      createdAt: DateTime(2026, 12, 3),
                    ),
                  ),
                ),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Salvar'));
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(find.byType(CustomerFormPage), findsNothing);
    expect(controller.saveCount, 0);
  });
}

class _CountingCustomersController extends CustomersController {
  int saveCount = 0;

  @override
  Future<Map<String, String>?> save(
    Customer customer, {
    required bool isNew,
  }) async {
    saveCount++;
    return null;
  }
}
