import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/models/product_unit.dart';
import 'package:field_orders/modules/products/widgets/product_card.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/theme/app_theme.dart';

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    AppTheme.code(Colors.black);
    await GoogleFonts.pendingFonts();
  });

  Future<void> pumpCard(WidgetTester tester, Product product) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ProductCard(product: product, onTap: () {}),
        ),
      ),
    );
  }

  final product = Product(
    uuid: 'p1',
    sku: 'CAF-500',
    name: 'Café 500 g',
    unit: ProductUnit.un,
    price: 16.95,
    isActive: true,
    createdAt: DateTime(2026, 12, 2),
  );

  testWidgets('leitor de tela lê nome, SKU e preço', (tester) async {
    await pumpCard(tester, product);

    final label = tester
        .getSemantics(find.bySemanticsLabel(RegExp('^Café')))
        .label;
    expect(label, startsWith('Café 500 g · CAF-500 · R\$'));
    expect(label, endsWith('/ UN · Sincronizado'));
  });

  testWidgets('parte vazia não deixa separador sobrando', (tester) async {
    await pumpCard(tester, product.copyWith(name: '', sku: ''));

    final label = tester
        .getSemantics(find.bySemanticsLabel(RegExp(r'^R\$')))
        .label;
    expect(label, startsWith('R\$'));
    expect(label, isNot(contains(' ·  · ')));
  });

  testWidgets('recusado: ícone de conflito e linha curta', (tester) async {
    await pumpCard(
      tester,
      Product(
        uuid: 'p1',
        sku: 'CAF-500',
        name: 'Café 500 g',
        unit: ProductUnit.un,
        price: 16.95,
        isActive: true,
        createdAt: DateTime(2026, 12, 2),
        syncStatus: SyncStatus.conflict,
        conflictReason: 'SKU já cadastrado',
      ),
    );

    expect(find.byIcon(Icons.sync_problem), findsOneWidget);
    expect(find.text('Conflito · Toque para resolver'), findsOneWidget);
  });
}
