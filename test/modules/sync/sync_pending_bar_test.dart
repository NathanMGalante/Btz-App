import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/modules/sync/sync_state.dart';
import 'package:field_orders/modules/sync/widgets/sync_pending_bar.dart';
import 'package:field_orders/shared/theme/app_theme.dart';

class FakeSyncController extends SyncController {
  FakeSyncController(this.initial);

  final SyncState initial;

  @override
  SyncState build() => initial;

  // ignore: use_setters_to_change_properties
  void emit(SyncState next) => state = next;
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    await GoogleFonts.pendingFonts();
  });

  Future<FakeSyncController> pumpBar(
    WidgetTester tester,
    SyncState state,
  ) async {
    final container = ProviderContainer(
      overrides: [
        syncControllerProvider.overrideWith(() => FakeSyncController(state)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: SyncPendingBar()),
        ),
      ),
    );
    return container.read(syncControllerProvider.notifier)
        as FakeSyncController;
  }

  final syncButton = find.widgetWithText(TextButton, 'Sincronizar agora');

  testWidgets('só itens em erro/conflito: aviso sem botão de sincronizar', (
    tester,
  ) async {
    await pumpBar(tester, const SyncState(isOnline: true, attentionCount: 2));

    expect(
      find.text('2 itens com erro ou conflito — toque no item para resolver'),
      findsOneWidget,
    );
    expect(find.textContaining('aguardando envio'), findsNothing);
    expect(syncButton, findsNothing);
  });

  testWidgets('pendentes e atenção: mostra os dois e o botão', (tester) async {
    await pumpBar(
      tester,
      const SyncState(isOnline: true, pendingCount: 1, attentionCount: 1),
    );

    expect(find.text('1 alteração aguardando envio'), findsOneWidget);
    expect(find.text('1 item com erro ou conflito'), findsOneWidget);
    expect(syncButton, findsOneWidget);
  });

  testWidgets('sync que zera pendentes tira a barra de envio', (tester) async {
    final sync = await pumpBar(
      tester,
      const SyncState(isOnline: true, pendingCount: 2, attentionCount: 1),
    );
    expect(find.text('2 alterações aguardando envio'), findsOneWidget);

    sync.emit(const SyncState(isOnline: true, attentionCount: 1));
    await tester.pump();

    expect(find.textContaining('aguardando envio'), findsNothing);
    expect(syncButton, findsNothing);
    expect(find.textContaining('1 item com erro ou conflito'), findsOneWidget);

    sync.emit(const SyncState(isOnline: true));
    await tester.pump();

    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('offline: só a contagem, sem "Sincronizar agora"', (
    tester,
  ) async {
    await pumpBar(tester, const SyncState(pendingCount: 3));

    expect(find.text('3 alterações aguardando envio'), findsOneWidget);
    expect(syncButton, findsNothing);
  });
}
