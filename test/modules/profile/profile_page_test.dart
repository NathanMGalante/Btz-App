import 'dart:async';

import 'package:field_orders/shared/session/session_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/auth/auth_controller.dart';
import 'package:field_orders/modules/auth/models/logout_mode.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/profile/pages/profile_page.dart';
import 'package:field_orders/modules/profile/profile_controller.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/modules/sync/sync_state.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/settings_dao.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';

class MockSettingsDao extends Mock implements SettingsDao {}

class FakeSessionController extends SessionController {
  FakeSessionController(this.initial);

  final SessionState initial;

  @override
  SessionState build() => initial;
}

/// Sair sem auth/DB reais: [pending] controla o fim da sincronização e
/// [logoutError] simula falha ao apagar.
class FakeProfileController extends ProfileController {
  /// Criado dentro do teste: Completer de fora da zona do relógio falso não
  /// avisa quem espera no `pump`.
  late Completer<int> pending;
  Object? logoutError;
  int prepareCalls = 0;
  int cancelCalls = 0;
  final logouts = <LogoutMode>[];

  @override
  Future<bool> build() async => false;

  @override
  Future<int> prepareLogout() {
    prepareCalls++;
    return pending.future;
  }

  @override
  Future<void> cancelLogout() async => cancelCalls++;

  @override
  Future<void> logout(LogoutMode mode) async {
    logouts.add(mode);
    if (logoutError != null) throw logoutError!;
  }
}

/// Conta o [cancelLogout] chamado depois que o Perfil foi descartado.
/// Biometria do aparelho simulada: [confirmed] é a resposta do sensor.
class FakeAuthController extends AuthController {
  int cancelCalls = 0;
  bool confirmed = true;
  int confirmCalls = 0;

  @override
  Future<void> cancelLogout() async => cancelCalls++;

  @override
  Future<bool> confirmBiometric() async {
    confirmCalls++;
    return confirmed;
  }
}

class FakeSyncController extends SyncController {
  @override
  SyncState build() => const SyncState();
}

void main() {
  late MockSettingsDao settingsDao;
  late FakeProfileController profile;
  late FakeAuthController auth;
  late bool biometric;
  late int biometricChecks;

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    await GoogleFonts.pendingFonts();
  });

  setUp(() {
    settingsDao = MockSettingsDao();
    when(() => settingsDao.read(any(), any())).thenAnswer((_) async => null);
    when(() => settingsDao.write(any(), any(), any())).thenAnswer((_) async {});
    profile = FakeProfileController();
    auth = FakeAuthController();
    biometric = true;
    biometricChecks = 0;
  });

  Future<void> pumpProfile(
    WidgetTester tester,
    UserType type, {
    bool fakeProfile = false,
    bool isOnline = true,
  }) => tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionControllerProvider.overrideWith(
          () => FakeSessionController(
            SessionState(
              status: SessionStatus.authenticated,
              user: User(
                uuid: 'user-1',
                name: 'Bia',
                email: 'bia@example.com',
                type: type,
                createdAt: DateTime(2026, 12, 2),
              ),
            ),
          ),
        ),
        settingsDaoProvider.overrideWithValue(settingsDao),
        biometricAvailabilityProvider.overrideWith((ref) {
          biometricChecks++;
          return biometric;
        }),
        isOnlineProvider.overrideWith((ref) => Stream.value(isOnline)),
        if (fakeProfile) profileControllerProvider.overrideWith(() => profile),
        authControllerProvider.overrideWith(() => auth),
        syncControllerProvider.overrideWith(FakeSyncController.new),
      ],
      child: MaterialApp(theme: AppTheme.light, home: const ProfilePage()),
    ),
  );

  testWidgets('admin vê papel e "Usuários do app"', (tester) async {
    await pumpProfile(tester, UserType.admin);
    await tester.pumpAndSettle();

    expect(find.text('Bia'), findsOneWidget);
    // Nunca atualizado: a linha não aparece.
    expect(find.textContaining('Atualizado em'), findsNothing);
    expect(find.text('bia@example.com'), findsOneWidget);
    expect(find.text('Administrador'), findsOneWidget);
    expect(find.text('Usuários do app'), findsOneWidget);
    expect(find.text('Entrar com biometria'), findsOneWidget);
    expect(find.text('Sair'), findsOneWidget);
  });

  testWidgets('vendedor não vê "Usuários do app"', (tester) async {
    await pumpProfile(tester, UserType.seller);
    await tester.pumpAndSettle();

    expect(find.text('Vendedor'), findsOneWidget);
    expect(find.text('Usuários do app'), findsNothing);
  });

  testWidgets('trocar o tema salva a escolha do usuário', (tester) async {
    await pumpProfile(tester, UserType.seller);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Escuro'));
    await tester.pumpAndSettle();

    verify(() => settingsDao.write('user-1', SettingsKeys.themeMode, 'dark'))
        .called(1);
  });

  group('Biometria', () {
    SwitchListTile biometricSwitch(WidgetTester tester) => tester.widget(
      find.widgetWithText(SwitchListTile, 'Entrar com biometria'),
    );

    testWidgets('indisponível esconde o item', (tester) async {
      biometric = false;
      await pumpProfile(tester, UserType.seller);
      await tester.pumpAndSettle();

      expect(find.text('Entrar com biometria'), findsNothing);
    });

    testWidgets('disponível habilita o switch', (tester) async {
      await pumpProfile(tester, UserType.seller);
      await tester.pumpAndSettle();

      expect(biometricSwitch(tester).onChanged, isNotNull);
    });

    testWidgets('voltar ao app reavalia: digital cadastrada libera', (
      tester,
    ) async {
      biometric = false;
      await pumpProfile(tester, UserType.seller);
      await tester.pumpAndSettle();
      final checksBefore = biometricChecks;

      biometric = true;
      // Sai para as configurações e volta.
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();

      expect(biometricChecks, checksBefore + 1);
      expect(biometricSwitch(tester).onChanged, isNotNull);
    });

    testWidgets('ativar só grava depois de confirmar a biometria', (
      tester,
    ) async {
      await pumpProfile(tester, UserType.seller);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Entrar com biometria'));
      await tester.pumpAndSettle();

      expect(auth.confirmCalls, 1);
      verify(
        () =>
            settingsDao.write('user-1', SettingsKeys.biometricEnabled, 'true'),
      ).called(1);
      expect(biometricSwitch(tester).value, isTrue);
    });

    testWidgets('biometria cancelada não ativa', (tester) async {
      auth.confirmed = false;
      await pumpProfile(tester, UserType.seller);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Entrar com biometria'));
      await tester.pumpAndSettle();

      expect(auth.confirmCalls, 1);
      verifyNever(
        () => settingsDao.write(any(), SettingsKeys.biometricEnabled, any()),
      );
      expect(biometricSwitch(tester).value, isFalse);
    });
  });

  group('Sair', () {
    Future<void> tapLeave(WidgetTester tester, {required int pending}) async {
      profile.pending = Completer<int>();
      await pumpProfile(tester, UserType.seller, fakeProfile: true);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sair'));
      await tester.pump();
      expect(find.text('Sincronizando…'), findsOneWidget);
      profile.pending.complete(pending);
      await tester.pumpAndSettle();
    }

    testWidgets('offline mostra só o spinner, sem "Sincronizando…"', (
      tester,
    ) async {
      profile.pending = Completer<int>();
      await pumpProfile(
        tester,
        UserType.seller,
        fakeProfile: true,
        isOnline: false,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sair'));
      await tester.pump();

      expect(find.text('Sincronizando…'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      profile.pending.complete(0);
      await tester.pumpAndSettle();
    });

    testWidgets('sair da tela durante a sincronização volta a enviar', (
      tester,
    ) async {
      profile.pending = Completer<int>();
      await pumpProfile(tester, UserType.seller, fakeProfile: true);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sair'));
      await tester.pump();

      await tester.pumpWidget(const SizedBox());
      profile.pending.complete(1);
      await tester.pump();

      expect(auth.cancelCalls, 1);
      expect(profile.logouts, isEmpty);
    });

    testWidgets('sem pendência confirma e apaga os dados', (tester) async {
      await tapLeave(tester, pending: 0);

      expect(find.text('Sair do app?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Sair'));
      await tester.pumpAndSettle();

      expect(profile.logouts, [LogoutMode.wipe]);
    });

    testWidgets('cancelar não sai', (tester) async {
      await tapLeave(tester, pending: 0);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(profile.logouts, isEmpty);
      expect(find.text('Sincronizando…'), findsNothing);
    });

    testWidgets('toque duplo durante a sincronização abre um só fluxo', (
      tester,
    ) async {
      profile.pending = Completer<int>();
      await pumpProfile(tester, UserType.seller, fakeProfile: true);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sair'));
      await tester.pump();
      await tester.tap(find.text('Sair'));
      await tester.pump();

      expect(profile.prepareCalls, 1);
      profile.pending.complete(0);
      await tester.pumpAndSettle();
    });

    testWidgets('com pendência "Ficar e sincronizar" fecha sem sair', (
      tester,
    ) async {
      await tapLeave(tester, pending: 2);

      expect(find.text('2 pedidos não foram enviados'), findsOneWidget);
      await tester.tap(find.text('Ficar e sincronizar'));
      await tester.pumpAndSettle();

      expect(profile.logouts, isEmpty);
      expect(profile.cancelCalls, 1);
    });

    testWidgets('com pendência "Sair e manter pendências" mantém', (
      tester,
    ) async {
      await tapLeave(tester, pending: 1);

      expect(find.text('1 pedido não foi enviado'), findsOneWidget);
      await tester.tap(find.text('Sair e manter pendências'));
      await tester.pumpAndSettle();

      expect(profile.logouts, [LogoutMode.keepPending]);
    });

    testWidgets('"Descartar e sair" pede confirmação antes de apagar', (
      tester,
    ) async {
      await tapLeave(tester, pending: 2);

      await tester.tap(find.text('Descartar e sair'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar pedidos?'), findsOneWidget);
      expect(profile.logouts, isEmpty);

      await tester.tap(find.widgetWithText(TextButton, 'Descartar e sair'));
      await tester.pumpAndSettle();

      expect(profile.logouts, [LogoutMode.wipe]);
    });

    testWidgets('cancelar o descarte não sai', (tester) async {
      await tapLeave(tester, pending: 2);

      await tester.tap(find.text('Descartar e sair'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(profile.logouts, isEmpty);
    });

    testWidgets('falha ao sair mostra erro e libera o botão', (tester) async {
      profile.logoutError = StateError('db');
      await tapLeave(tester, pending: 0);

      await tester.tap(find.widgetWithText(TextButton, 'Sair'));
      await tester.pumpAndSettle();

      expect(
        find.text('Não foi possível sair. Tente novamente.'),
        findsOneWidget,
      );
      expect(find.text('Sincronizando…'), findsNothing);
    });

    testWidgets('falha ao sincronizar mostra erro', (tester) async {
      profile.pending = Completer<int>();
      await pumpProfile(tester, UserType.seller, fakeProfile: true);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sair'));
      await tester.pump();
      profile.pending.completeError(Exception('db'));
      await tester.pumpAndSettle();

      expect(
        find.text('Não foi possível sair. Tente novamente.'),
        findsOneWidget,
      );
      expect(profile.logouts, isEmpty);
    });
  });
}
