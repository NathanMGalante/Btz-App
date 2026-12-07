import 'package:field_orders/modules/orders/models/order_item.dart';
import 'package:field_orders/modules/orders/widgets/order_item_tile.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/utils/currency_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    await GoogleFonts.pendingFonts();
  });

  Future<List<int>> pumpTile(WidgetTester tester, int quantity) async {
    final changes = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: OrderItemTile(
            item: OrderItem(
              productUuid: 'p1',
              productName: 'Arroz',
              quantity: quantity,
              unitPrice: 10.00,
              position: 1,
            ),
            onQuantityChanged: changes.add,
            onRemove: () {},
          ),
        ),
      ),
    );
    return changes;
  }

  testWidgets('stepper para em 9999', (tester) async {
    await pumpTile(tester, OrderItemTile.maxQuantity);
    final increase = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.add),
    );
    expect(increase.onPressed, isNull);
  });

  testWidgets('digitação aceita até 4 dígitos (máx. 9999)', (tester) async {
    final changes = await pumpTile(tester, 3);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '1234');
    expect(changes, [1234]);
  });

  testWidgets('zero ou vazio não muda a quantidade', (tester) async {
    final changes = await pumpTile(tester, 3);
    await tester.enterText(find.byType(TextField), '0');
    await tester.enterText(find.byType(TextField), '');
    expect(changes, isEmpty);
  });

  testWidgets('zero e toque fora: tira o foco e volta para 1', (tester) async {
    final changes = await pumpTile(tester, 3);
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '0');
    await tester.tapAt(const Offset(5, 590));
    await tester.pump();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.focusNode!.hasFocus, isFalse);
    expect(field.controller!.text, '1');
    expect(changes, [1]);
  });

  testWidgets('mudar quantidade atualiza o bloco quantidade e total', (
    tester,
  ) async {
    await pumpTile(tester, 3);
    expect(find.text('Valor unitário'), findsOneWidget);
    expect(find.text(CurrencyUtils.format(10)), findsOneWidget);
    expect(find.text(CurrencyUtils.format(30)), findsOneWidget);

    await pumpTile(tester, 5);
    expect(find.text('5'), findsWidgets);
    expect(find.text(CurrencyUtils.format(50)), findsOneWidget);
  });

  testWidgets('preço atualizado mostra o antigo e o aviso', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: OrderItemTile(
            item: const OrderItem(
              productUuid: 'p1',
              productName: 'Arroz',
              quantity: 1,
              unitPrice: 12.00,
              position: 1,
            ),
            previousUnitPrice: 10.00,
            isUnavailable: true,
            onQuantityChanged: (_) {},
            onRemove: () {},
          ),
        ),
      ),
    );

    expect(find.textContaining('preço atualizado'), findsOneWidget);
    expect(find.textContaining('Produto indisponível'), findsOneWidget);
  });
}
