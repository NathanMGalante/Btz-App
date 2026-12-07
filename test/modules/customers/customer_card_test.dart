import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/customers/widgets/customer_card.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/theme/app_theme.dart';

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    await GoogleFonts.pendingFonts();
  });

  Future<void> pumpCard(WidgetTester tester, SyncStatus status) =>
      tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: CustomerCard(
              customer: Customer(
                uuid: 'c1',
                name: 'Mercado Bom Preço Ltda',
                document: '11222333000181',
                createdAt: DateTime(2026, 12, 3),
                syncStatus: status,
              ),
              onTap: () {},
            ),
          ),
        ),
      );

  testWidgets('mostra o indicador de sync dos 3 estados', (tester) async {
    for (final (status, icon) in [
      (SyncStatus.synced, Icons.cloud_done_outlined),
      (SyncStatus.pending, Icons.cloud_off_outlined),
      (SyncStatus.conflict, Icons.sync_problem),
    ]) {
      await pumpCard(tester, status);
      expect(find.byIcon(icon), findsOneWidget);
    }
  });

  testWidgets('conflito e erro ganham linha curta', (tester) async {
    await pumpCard(tester, SyncStatus.conflict);
    expect(find.text('Conflito · Toque para resolver'), findsOneWidget);

    await pumpCard(tester, SyncStatus.rejected);
    expect(find.textContaining('Erro:'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });

  testWidgets('sincronizado não mostra a linha de conflito', (tester) async {
    await pumpCard(tester, SyncStatus.synced);
    expect(find.textContaining('Conflito'), findsNothing);
    expect(find.textContaining('Erro'), findsNothing);
  });
}
