import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/customers/widgets/customer_card.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/widgets/order_card.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/models/product_unit.dart';
import 'package:field_orders/modules/products/widgets/product_card.dart';
import 'package:field_orders/modules/users/widgets/user_card.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/utils/currency_utils.dart';
import 'package:field_orders/shared/widgets/search_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const narrow = Size(320, 640);
  final longText = 'Supermercado Atacadista Bom Preço do Nordeste ' * 3;

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    // SKU usa Roboto Mono: carregar antes evita animação pendente no fim.
    AppTheme.code(Colors.black);
    await GoogleFonts.pendingFonts();
  });

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = narrow;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: ListView(children: [child])),
      ),
    );
  }

  /// Todo texto com o conteúdo longo fica em uma linha, com reticências.
  void expectSingleLine(WidgetTester tester, String text) {
    final widget = tester.widget<Text>(find.text(text));
    expect(widget.maxLines, 1);
    expect(widget.overflow, TextOverflow.ellipsis);
    expect(tester.takeException(), isNull);
  }

  testWidgets('cliente: razão social, "Recife/PE" e CNPJ em linhas fixas', (
    tester,
  ) async {
    await pump(
      tester,
      CustomerCard(
        customer: Customer(
          uuid: 'c1',
          name: longText,
          document: '11222333000181',
          city: 'Recife',
          state: 'PE',
          createdAt: DateTime(2026, 12, 4),
        ),
        onTap: () {},
      ),
    );
    expectSingleLine(tester, longText);
    expectSingleLine(tester, '11.222.333/0001-81');
    expectSingleLine(tester, 'Recife/PE');
  });

  testWidgets('produto com nome e SKU longos', (tester) async {
    await pump(
      tester,
      ProductCard(
        product: Product(
          uuid: 'p1',
          sku: 'A' * 40,
          name: longText,
          unit: ProductUnit.box,
          price: 99999999.99,
          isActive: false,
          createdAt: DateTime(2026, 12, 4),
        ),
      ),
    );
    expectSingleLine(tester, longText);
    expectSingleLine(tester, 'A' * 40);
    expectSingleLine(tester, CurrencyUtils.format(99999999.99));
    expectSingleLine(tester, 'BOX');
  });

  testWidgets('pedido com cliente longo', (tester) async {
    await pump(
      tester,
      OrderCard(
        order: Order(
          status: OrderStatus.draft,
          customerUuid: 'c1',
          customerName: longText,
          total: 99999999.99,
          createdAt: DateTime(2026, 12, 4),
          updatedAt: DateTime(2026, 12, 4),
          syncStatus: SyncStatus.pending,
        ),
        onTap: () {},
      ),
    );
    expectSingleLine(tester, longText);
  });

  testWidgets('usuário com nome e e-mail longos', (tester) async {
    final email = '${'vendedor' * 8}@grupobtz.com.br';
    await pump(
      tester,
      UserCard(
        user: User(
          uuid: 'u1',
          name: longText,
          email: email,
          type: UserType.seller,
          createdAt: DateTime(2026, 12, 4),
        ),
      ),
    );
    expectSingleLine(tester, longText);
    expectSingleLine(tester, email);
  });

  // Regressão: o InputDecorationTheme global deixava hint e texto no topo.
  testWidgets('busca: hint e texto centralizados com o ícone', (tester) async {
    await pump(
      tester,
      SearchField(hint: 'Buscar por cliente', onChanged: (_) {}),
    );
    final iconCenter = tester.getCenter(find.byIcon(Icons.search)).dy;
    expect(
      tester.getCenter(find.text('Buscar por cliente')).dy,
      moreOrLessEquals(iconCenter, epsilon: 2),
    );

    await tester.enterText(find.byType(TextField), 'Mercado');
    await tester.pump();
    expect(
      tester.getCenter(find.byType(EditableText)).dy,
      moreOrLessEquals(iconCenter, epsilon: 2),
    );
  });
}
