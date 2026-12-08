import 'package:field_orders/modules/orders/models/order_item.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/widgets/order_card.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Order orderOf(OrderStatus status, SyncStatus syncStatus) => Order(
    serverUuid: '9f1c2d3e-0000-0000-0000-000000000000',
    status: status,
    syncStatus: syncStatus,
    customerUuid: 'customer-1',
    customerName: 'Mercado Bom Preço',
    sellerUuid: 'seller-1',
    sellerName: 'Bia Vendedora',
    total: 50.85,
    version: 1,
    createdAt: DateTime(2026, 12, 3),
    updatedAt: DateTime(2026, 12, 3),
  );

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    AppTheme.code(Colors.black);
    await GoogleFonts.pendingFonts();
  });

  Future<void> pumpCard(
    WidgetTester tester, {
    bool showSeller = false,
    Order? order,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: OrderCard(
          order: order ?? orderOf(OrderStatus.draft, SyncStatus.synced),
          showSeller: showSeller,
          onTap: () {},
        ),
      ),
    ),
  );

  testWidgets('admin vê o vendedor do pedido', (tester) async {
    await pumpCard(tester, showSeller: true);
    expect(find.textContaining('Bia Vendedora'), findsOneWidget);
  });

  testWidgets('bloco com "Status" e "Total" como pares rótulo/valor', (
    tester,
  ) async {
    await pumpCard(tester);
    expect(find.text('Status'), findsOneWidget);
    expect(find.text('Total'), findsOneWidget);
    expect(find.text('R\$ 50,85'), findsOneWidget);
  });

  testWidgets('vendedor não vê a linha do vendedor', (tester) async {
    await pumpCard(tester, showSeller: false);
    expect(find.textContaining('Bia Vendedora'), findsNothing);
  });

  testWidgets('itens do cache não aparecem no card; mostra "Criado em"', (
    tester,
  ) async {
    await pumpCard(
      tester,
      order: orderOf(OrderStatus.draft, SyncStatus.synced).copyWith(
        items: const [
          OrderItem(
            productUuid: 'p1',
            productName: 'Produto 1',
            quantity: 3,
            unitPrice: 24,
            position: 1,
          ),
        ],
      ),
    );
    expect(find.textContaining('Produto 1'), findsNothing);
    expect(find.text('Criado em 03/12/2026 00:00'), findsOneWidget);
  });

  testWidgets('updated_at diferente continua mostrando "Criado em"', (
    tester,
  ) async {
    await pumpCard(
      tester,
      order: orderOf(
        OrderStatus.draft,
        SyncStatus.synced,
      ).copyWith(updatedAt: DateTime(2026, 12, 4, 9, 30)),
    );
    expect(find.text('Criado em 03/12/2026 00:00'), findsOneWidget);
    expect(find.textContaining('Editado em'), findsNothing);
  });

  group('status e indicador de sync', () {
    Finder syncSemantics(String label) => find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == label,
    );
    const icons = {
      SyncStatus.synced: Icons.cloud_done_outlined,
      SyncStatus.pending: Icons.cloud_off_outlined,
      SyncStatus.conflict: Icons.sync_problem,
    };
    final cases = [
      (OrderStatus.draft, SyncStatus.synced, 'Rascunho'),
      (OrderStatus.draft, SyncStatus.pending, 'Rascunho'),
      (OrderStatus.sent, SyncStatus.pending, 'Enviado'),
      (OrderStatus.invoiced, SyncStatus.pending, 'Faturado'),
      (OrderStatus.sent, SyncStatus.synced, 'Enviado'),
      (OrderStatus.invoiced, SyncStatus.synced, 'Faturado'),
      (OrderStatus.sent, SyncStatus.conflict, 'Enviado'),
    ];
    for (final (status, sync, label) in cases) {
      testWidgets('${status.name} + ${sync.name} → $label', (tester) async {
        await pumpCard(tester, order: orderOf(status, sync));
        expect(find.text(label), findsOneWidget);
        // Só ícone no card: a palavra do sync fica no Semantics/tooltip.
        expect(find.byIcon(icons[sync]!), findsOneWidget);
        expect(syncSemantics(sync.label), findsOneWidget);
        expect(find.text(sync.label), findsNothing);
        final awaitingSend =
            status == OrderStatus.sent && sync == SyncStatus.pending;
        expect(
          find.byIcon(Icons.hourglass_top),
          awaitingSend ? findsOneWidget : findsNothing,
        );
        expect(
          syncSemantics('Aguardando envio'),
          awaitingSend ? findsOneWidget : findsNothing,
        );
      });
    }

    testWidgets('sincronizando: Enviado pendente troca ampulheta por loading', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: OrderCard(
              order: orderOf(OrderStatus.sent, SyncStatus.pending),
              isSyncing: true,
              onTap: () {},
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.hourglass_top), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNWidgets(2));
      expect(syncSemantics('Aguardando envio'), findsOneWidget);
    });

    testWidgets('sincronizando: pendente mostra loading no lugar do ícone', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: OrderCard(
              order: orderOf(OrderStatus.draft, SyncStatus.pending),
              isSyncing: true,
              onTap: () {},
            ),
          ),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off_outlined), findsNothing);
    });

    testWidgets('conflito: "Conflito · Toque para resolver"', (tester) async {
      await pumpCard(
        tester,
        order: orderOf(OrderStatus.sent, SyncStatus.conflict),
      );
      expect(find.text('Conflito · Toque para resolver'), findsOneWidget);
      expect(find.text('Enviado'), findsOneWidget);
    });
  });
}
