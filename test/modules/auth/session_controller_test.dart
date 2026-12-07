import 'dart:async';

import 'package:field_orders/modules/splash/splash_route.dart';
import 'package:field_orders/shared/session/session_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/auth/auth_api.dart';
import 'package:field_orders/modules/auth/auth_controller.dart';
import 'package:field_orders/modules/auth/models/auth.dart';
import 'package:field_orders/modules/auth/models/logout_mode.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/splash/splash_controller.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/settings_dao.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/network/rest_client.dart';
import 'package:field_orders/shared/providers/core_providers.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/storage/secure_storage_service.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';

class MockSecureStorage extends Mock implements SecureStorageService {}

class MockConnectivity extends Mock implements ConnectivityService {}

class MockRestClient extends Mock implements RestClient {}

class MockSettingsDao extends Mock implements SettingsDao {}

class MockAuthApi extends Mock implements AuthApi {}

void main() {
  final user = User(
    uuid: 'user-1',
    name: 'Bia',
    email: 'bia@example.com',
    type: UserType.seller,
    createdAt: DateTime(2026, 12, 2),
  );
  final validUntil = DateTime.now().add(const Duration(hours: 3));
  final expiredAt = DateTime.now().subtract(const Duration(hours: 1));

  late MockSecureStorage storage;
  late MockConnectivity connectivity;
  late MockRestClient restClient;
  late MockSettingsDao settingsDao;
  late MockAuthApi authApi;
  late StreamController<void> sessionInvalid;
  late StreamController<bool> connectivityChanges;
  late bool availability;

  ProviderContainer createContainer({
    String envApiKey = '',
    String envApiBaseUrl = 'https://api.test',
  }) {
    final container = ProviderContainer(
      overrides: [
        secureStorageProvider.overrideWithValue(storage),
        connectivityServiceProvider.overrideWithValue(connectivity),
        restClientProvider.overrideWithValue(restClient),
        settingsDaoProvider.overrideWithValue(settingsDao),
        authApiProvider.overrideWithValue(authApi),
        envApiKeyProvider.overrideWithValue(envApiKey),
        envApiBaseUrlProvider.overrideWithValue(envApiBaseUrl),
        biometricAvailabilityProvider.overrideWith((ref) => availability),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  void givenSavedSession({
    required DateTime expiresAt,
    required bool isOnline,
    bool biometricEnabled = false,
  }) {
    when(() => storage.getToken()).thenAnswer((_) async => 'token');
    when(() => storage.getUser()).thenAnswer((_) async => user.toMap());
    when(() => storage.getExpiresAt()).thenAnswer((_) async => expiresAt);
    when(() => connectivity.isOnline()).thenAnswer((_) async => isOnline);
    when(() => settingsDao.read(user.uuid, SettingsKeys.biometricEnabled))
        .thenAnswer((_) async => biometricEnabled ? 'true' : null);
  }

  void verifyLocalDataKept() {
    verifyNever(() => settingsDao.write(any(), any(), any()));
  }

  setUpAll(() {
    registerFallbackValue(DateTime(2026));
    registerFallbackValue(<String, dynamic>{});
  });

  setUp(() {
    storage = MockSecureStorage();
    connectivity = MockConnectivity();
    restClient = MockRestClient();
    settingsDao = MockSettingsDao();
    authApi = MockAuthApi();
    sessionInvalid = StreamController<void>.broadcast();
    connectivityChanges = StreamController<bool>.broadcast();
    availability = true;
    addTearDown(sessionInvalid.close);
    addTearDown(connectivityChanges.close);

    when(() => restClient.onSessionInvalid)
        .thenAnswer((_) => sessionInvalid.stream);
    when(() => connectivity.onStatusChange)
        .thenAnswer((_) => connectivityChanges.stream);
    when(() => storage.deleteToken()).thenAnswer((_) async {});
    when(() => storage.deleteExpiresAt()).thenAnswer((_) async {});
    when(() => storage.deleteUser()).thenAnswer((_) async {});
  });

  group('SplashController (regras de partida)', () {
    test('regra 1: sem token salvo vai para o login', () async {
      when(() => storage.getToken()).thenAnswer((_) async => null);
      when(() => storage.getUser()).thenAnswer((_) async => null);

      final route = await createContainer().read(
        splashControllerProvider.future,
      );

      expect(route, SplashRoute.login);
    });

    test(
      'regra 2: expirado + online remove só o token e vai ao login',
      () async {
        givenSavedSession(expiresAt: expiredAt, isOnline: true);
        final container = createContainer();

        final route = await container.read(splashControllerProvider.future);

        expect(route, SplashRoute.login);
        expect(
          container.read(sessionControllerProvider).status,
          SessionStatus.unauthenticated,
        );
        verify(() => storage.deleteToken()).called(1);
        verify(() => storage.deleteExpiresAt()).called(1);
        verifyNever(() => storage.deleteUser());
        verifyLocalDataKept();
      },
    );

    test('regra 3: token válido online entra direto', () async {
      givenSavedSession(expiresAt: validUntil, isOnline: true);
      final container = createContainer();

      final route = await container.read(splashControllerProvider.future);

      expect(route, SplashRoute.home);
      expect(container.read(sessionControllerProvider).user?.uuid, user.uuid);
    });

    test(
      'regra 3: token válido com biometria ativada pede biometria',
      () async {
        givenSavedSession(
          expiresAt: validUntil,
          isOnline: false,
          biometricEnabled: true,
        );

        final route = await createContainer().read(
          splashControllerProvider.future,
        );

        expect(route, SplashRoute.biometric);
      },
    );

    test('regra 4: expirado + offline entra com aviso, sem sync', () async {
      givenSavedSession(expiresAt: expiredAt, isOnline: false);
      final container = createContainer();

      final route = await container.read(splashControllerProvider.future);
      final session = container.read(sessionControllerProvider);

      expect(route, SplashRoute.home);
      expect(session.status, SessionStatus.expiredOffline);
      expect(session.canSync, isFalse);
      verifyNever(() => storage.deleteToken());
    });

    test(
      'regra 4: expirado + offline com biometria ativada bloqueia',
      () async {
        givenSavedSession(
          expiresAt: expiredAt,
          isOnline: false,
          biometricEnabled: true,
        );
        final container = createContainer();

        final route = await container.read(splashControllerProvider.future);

        expect(route, SplashRoute.biometric);
        expect(container.read(sessionControllerProvider).isExpired, isTrue);
      },
    );

    for (final isOnline in [true, false]) {
      test('biometria ativada mas indisponível (online: $isOnline) segue '
          'como sem biometria', () async {
        givenSavedSession(
          expiresAt: validUntil,
          isOnline: isOnline,
          biometricEnabled: true,
        );
        availability = false;
        final container = createContainer();

        final route = await container.read(splashControllerProvider.future);

        expect(route, SplashRoute.home);
        expect(container.read(sessionControllerProvider).user?.uuid, user.uuid);
        verifyLocalDataKept();
      });
    }

    test('biometria ativada mas indisponível, expirado offline entra sem '
        'sync', () async {
      givenSavedSession(
        expiresAt: expiredAt,
        isOnline: false,
        biometricEnabled: true,
      );
      availability = false;

      final container = createContainer();

      final route = await container.read(splashControllerProvider.future);

      expect(route, SplashRoute.home);
      expect(
        container.read(sessionControllerProvider).status,
        SessionStatus.expiredOffline,
      );
    });
  });

  group('SessionController', () {
    test('conexão volta com token expirado leva ao login', () async {
      givenSavedSession(expiresAt: expiredAt, isOnline: false);
      final container = createContainer();
      await container.read(splashControllerProvider.future);

      connectivityChanges.add(true);
      await pumpEventQueue();

      expect(
        container.read(sessionControllerProvider).status,
        SessionStatus.unauthenticated,
      );
      verify(() => storage.deleteToken()).called(1);
      verifyLocalDataKept();
    });

    test('401 limpa o token, mantém dados e vai ao login', () async {
      givenSavedSession(expiresAt: validUntil, isOnline: true);
      final container = createContainer();
      await container.read(splashControllerProvider.future);

      sessionInvalid.add(null);
      await pumpEventQueue();

      final session = container.read(sessionControllerProvider);
      expect(session.status, SessionStatus.unauthenticated);
      expect(session.canSync, isFalse);
      verify(() => storage.deleteToken()).called(1);
      verifyNever(() => storage.deleteUser());
      verifyLocalDataKept();
    });
  });

  group('AuthController', () {
    test('sem URL da API mostra erro e não chama a API', () async {
      final container = createContainer(envApiBaseUrl: '');

      await container
          .read(authControllerProvider.notifier)
          .login(email: 'bia@example.com', password: 'secret');

      expect(
        container.read(authControllerProvider).errorMessage,
        AuthController.missingBaseUrlMessage,
      );
      verifyZeroInteractions(authApi);
    });

    test('sem X-Api-Key mostra erro e não chama a API', () async {
      final container = createContainer();

      await container
          .read(authControllerProvider.notifier)
          .login(email: 'bia@example.com', password: 'secret');

      expect(
        container.read(authControllerProvider).errorMessage,
        AuthController.missingApiKeyMessage,
      );
      verifyZeroInteractions(authApi);
    });

    test('login salva sessão e oferece biometria', () async {
      when(() => storage.setToken(any())).thenAnswer((_) async {});
      when(() => storage.setExpiresAt(any())).thenAnswer((_) async {});
      when(() => storage.setUser(any())).thenAnswer((_) async {});
      when(() => settingsDao.read(user.uuid, SettingsKeys.biometricEnabled))
          .thenAnswer((_) async => null);
      when(() => authApi.login(email: 'bia@example.com', password: 'secret'))
          .thenAnswer(
            (_) async =>
                Auth(accessToken: 'token', expiresAt: validUntil, user: user),
          );
      final container = createContainer(envApiKey: 'env-key');

      await container
          .read(authControllerProvider.notifier)
          .login(email: ' bia@example.com ', password: 'secret');

      verify(() => storage.setToken('token')).called(1);
      verify(() => storage.setExpiresAt(validUntil)).called(1);
      expect(
        container.read(sessionControllerProvider).status,
        SessionStatus.authenticated,
      );
      expect(
        container.read(authControllerProvider).shouldOfferBiometric,
        isTrue,
      );
    });

    test('erro da API vira mensagem', () async {
      when(
        () => authApi.login(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(
        const ApiException(status: 401, message: 'E-mail ou senha inválidos'),
      );
      final container = createContainer(envApiKey: 'key');

      await container
          .read(authControllerProvider.notifier)
          .login(email: 'bia@example.com', password: 'errada');

      expect(
        container.read(authControllerProvider).errorMessage,
        'E-mail ou senha inválidos',
      );
    });

    test('erro inesperado sai do loading com mensagem genérica', () async {
      when(
        () => authApi.login(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(const FormatException('corpo inválido'));
      final container = createContainer(envApiKey: 'key');

      await container
          .read(authControllerProvider.notifier)
          .login(email: 'bia@example.com', password: 'secret');

      final state = container.read(authControllerProvider);
      expect(state.isLoading, isFalse);
      expect(state.errorMessage, AuthController.unexpectedErrorMessage);
    });

    test('logout apaga só credenciais mesmo com servidor fora', () async {
      when(() => authApi.logout())
          .thenThrow(const ApiException(status: null, message: 'Sem conexão'));
      final container = createContainer();

      await container
          .read(authControllerProvider.notifier)
          .logout(mode: LogoutMode.keepPending);

      verify(() => storage.deleteToken()).called(1);
      verify(() => storage.deleteUser()).called(1);
      expect(
        container.read(sessionControllerProvider).status,
        SessionStatus.unauthenticated,
      );
      verifyLocalDataKept();
    });
  });
}
