import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/pages/customers_page.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/modules/sync/sync_state.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';

class MockCustomersRepository extends Mock implements CustomersRepository {}

class MockConnectivityService extends Mock implements ConnectivityService {}

class FakeSyncController extends SyncController {
  @override
  SyncState build() => const SyncState();

  // ignore: use_setters_to_change_properties
  void emit(SyncState next) => state = next;
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    // Fonte de código do card: carrega antes do teste.
    AppTheme.code(Colors.black);
    await GoogleFonts.pendingFonts();
  });

  testWidgets('fim do sync recarrega a lista', (tester) async {
    final repository = MockCustomersRepository();
    final connectivity = MockConnectivityService();
    when(connectivity.isOnline).thenAnswer((_) async => false);
    when(() => repository.fetchPage(page: 1, search: any(named: 'search')))
        .thenAnswer((_) async => []);
    final container = ProviderContainer(
      overrides: [
        syncControllerProvider.overrideWith(FakeSyncController.new),
        customersRepositoryProvider.overrideWithValue(repository),
        connectivityServiceProvider.overrideWithValue(connectivity),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light, home: const CustomersPage()),
      ),
    );
    await tester.pumpAndSettle();
    verify(() => repository.fetchPage(page: 1, search: any(named: 'search')))
        .called(1);

    final sync =
        container.read(syncControllerProvider.notifier) as FakeSyncController;
    sync.emit(const SyncState(isSyncing: true));
    await tester.pump();
    sync.emit(const SyncState());
    await tester.pumpAndSettle();

    verify(() => repository.fetchPage(page: 1, search: any(named: 'search')))
        .called(1);
  });
}
