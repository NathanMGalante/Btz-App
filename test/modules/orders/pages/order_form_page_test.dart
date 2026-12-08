import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/orders/models/order_item.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/order_form_controller.dart';
import 'package:field_orders/modules/orders/order_form_state.dart';
import 'package:field_orders/modules/orders/pages/order_form_page.dart';
import 'package:field_orders/shared/theme/app_theme.dart';

/// Controller sem banco: começa com os itens do pedido e grava as chamadas
/// de `save`.
class FakeOrderFormController extends OrderFormController {
  FakeOrderFormController(super.args, this.sends);

  final List<bool> sends;

  @override
  OrderFormState build() => OrderFormState(items: [...?order?.items]);

  @override
  Future<bool> save(String notes, {bool shouldSend = false}) async {
    sends.add(shouldSend);
    return true;
  }
}

void main() {
  const item = OrderItem(
    productUuid: 'product-1',
    productName: 'Café 500g',
    quantity: 2,
    unitPrice: 10.00,
    position: 1,
  );

  Order draftOf({List<OrderItem> items = const [item]}) => Order(
    localId: 1,
    status: OrderStatus.draft,
    customerUuid: 'customer-1',
    customerName: 'Mercado Bom Preço',
    total: 20.00,
    createdAt: DateTime(2026, 12, 5),
    updatedAt: DateTime(2026, 12, 5),
    items: items,
  );

  late List<bool> sends;

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    await GoogleFonts.pendingFonts();
  });

  setUp(() => sends = []);

  /// Abre o form por cima de uma tela, para o voltar ter para onde ir.
  Future<void> pumpForm(WidgetTester tester, {Order? order}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          orderFormControllerProvider((
            order: order,
            customer: null,
            repeat: null,
          )).overrideWith(
            () => FakeOrderFormController((
              order: order,
              customer: null,
              repeat: null,
            ), sends),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<bool>(
                    builder: (_) => OrderFormPage(order: order),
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
  }

  Future<void> goBack(WidgetTester tester) async {
    await tester.pageBack();
    await tester.pumpAndSettle();
  }

  // Regressão: o botão do rodapé herdava largura mínima infinita do tema e a
  // tela abria em branco.
  testWidgets('novo pedido abre com o tema real sem erro de layout', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(theme: AppTheme.light, home: const OrderFormPage()),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Cliente'), findsOneWidget);
    expect(find.text('Enviar'), findsOneWidget);
    expect(find.text('Salvar como rascunho'), findsOneWidget);
  });

  group('rodapé', () {
    testWidgets('Enviar salva com shouldSend = true', (tester) async {
      await pumpForm(tester, order: draftOf());

      await tester.tap(find.text('Enviar'));
      await tester.pumpAndSettle();

      expect(sends, [true]);
      expect(find.byType(OrderFormPage), findsNothing);
    });

    testWidgets('Salvar como rascunho salva com shouldSend = false', (
      tester,
    ) async {
      await pumpForm(tester, order: draftOf());
      await tester.enterText(
        find.widgetWithText(TextField, 'Observação'),
        'Entregar pela manhã',
      );

      await tester.tap(find.text('Salvar como rascunho'));
      await tester.pumpAndSettle();

      expect(sends, [false]);
      expect(find.byType(OrderFormPage), findsNothing);
    });

    testWidgets('edição sem alteração: Salvar só fecha, sem gravar', (
      tester,
    ) async {
      await pumpForm(tester, order: draftOf());

      await tester.tap(find.text('Salvar como rascunho'));
      await tester.pumpAndSettle();

      expect(sends, isEmpty);
      expect(find.byType(OrderFormPage), findsNothing);
    });
  });

  group('sair do formulário', () {
    testWidgets('só abriu: sai sem alerta', (tester) async {
      await pumpForm(tester);

      await goBack(tester);

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(OrderFormPage), findsNothing);
    });

    testWidgets('só observação: Sair e Permanecer', (tester) async {
      await pumpForm(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Observação'),
        'Entregar cedo',
      );

      await goBack(tester);
      expect(find.text('Há dados não salvos'), findsOneWidget);
      expect(find.text('Salvar como rascunho e sair'), findsNothing);
      await tester.tap(find.text('Permanecer'));
      await tester.pumpAndSettle();
      expect(find.byType(OrderFormPage), findsOneWidget);

      await goBack(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Sair'));
      await tester.pumpAndSettle();
      expect(find.byType(OrderFormPage), findsNothing);
      expect(sends, isEmpty);
    });

    testWidgets('rascunho sem itens alterado: só Sair e Permanecer', (
      tester,
    ) async {
      await pumpForm(tester, order: draftOf(items: const []));
      await tester.enterText(
        find.widgetWithText(TextField, 'Observação'),
        'Nova observação',
      );

      await goBack(tester);

      expect(find.text('Sair'), findsOneWidget);
      expect(find.text('Salvar como rascunho e sair'), findsNothing);
    });

    testWidgets('com produto: três opções; salvar rascunho e sair', (
      tester,
    ) async {
      await pumpForm(tester, order: draftOf());
      await tester.enterText(
        find.widgetWithText(TextField, 'Observação'),
        'Nova observação',
      );

      await goBack(tester);
      expect(find.text('Sair sem salvar'), findsOneWidget);
      expect(find.text('Permanecer'), findsOneWidget);
      await tester.tap(find.text('Salvar como rascunho e sair'));
      await tester.pumpAndSettle();

      expect(sends, [false]);
      expect(find.byType(OrderFormPage), findsNothing);
    });

    testWidgets('com produto: sair sem salvar não grava', (tester) async {
      await pumpForm(tester, order: draftOf());
      await tester.enterText(
        find.widgetWithText(TextField, 'Observação'),
        'Nova observação',
      );

      await goBack(tester);
      await tester.tap(find.text('Sair sem salvar'));
      await tester.pumpAndSettle();

      expect(sends, isEmpty);
      expect(find.byType(OrderFormPage), findsNothing);
    });

    testWidgets('rascunho sem alteração: sai sem alerta', (tester) async {
      await pumpForm(tester, order: draftOf());

      await goBack(tester);

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(OrderFormPage), findsNothing);
    });
  });
}
