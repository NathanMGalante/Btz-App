import 'dart:async';

import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/splash/splash_controller.dart';
import 'package:field_orders/modules/splash/splash_route.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/settings_dao.dart';
import 'package:field_orders/shared/network/rest_client.dart';
import 'package:field_orders/shared/providers/core_providers.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_status.dart';
import 'package:field_orders/shared/storage/secure_storage_service.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockSecureStorage extends Mock implements SecureStorageService {}

class MockConnectivity extends Mock implements ConnectivityService {}

class MockRestClient extends Mock implements RestClient {}

class MockSettingsDao extends Mock implements SettingsDao {}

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
  late StreamController<void> sessionInvalid;

  ProviderContainer createContainer() {
    final container = ProviderContainer(
      overrides: [
        secureStorageProvider.overrideWithValue(storage),
        connectivityServiceProvider.overrideWithValue(connectivity),
        restClientProvider.overrideWithValue(restClient),
        settingsDaoProvider.overrideWithValue(settingsDao),
        biometricAvailabilityProvider.overrideWith((ref) => true),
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

  setUp(() {
    storage = MockSecureStorage();
    connectivity = MockConnectivity();
    restClient = MockRestClient();
    settingsDao = MockSettingsDao();
    sessionInvalid = StreamController<void>.broadcast();
    addTearDown(sessionInvalid.close);

    when(() => restClient.onSessionInvalid)
        .thenAnswer((_) => sessionInvalid.stream);
    when(() => connectivity.onStatusChange)
        .thenAnswer((_) => const Stream<bool>.empty());
    when(() => storage.deleteToken()).thenAnswer((_) async {});
    when(() => storage.deleteExpiresAt()).thenAnswer((_) async {});
  });

  Future<SplashRoute> start(ProviderContainer container) =>
      container.read(splashControllerProvider.future);

  test('should go to login when there is no saved token', () async {
    when(() => storage.getToken()).thenAnswer((_) async => null);
    when(() => storage.getUser()).thenAnswer((_) async => null);

    expect(await start(createContainer()), SplashRoute.login);
  });

  test('should go to login when the token is expired and online', () async {
    givenSavedSession(expiresAt: expiredAt, isOnline: true);
    final container = createContainer();

    expect(await start(container), SplashRoute.login);
    expect(
      container.read(sessionControllerProvider).status,
      SessionStatus.unauthenticated,
    );
  });

  test('should authenticate when the token is valid', () async {
    givenSavedSession(expiresAt: validUntil, isOnline: true);
    final container = createContainer();

    expect(await start(container), SplashRoute.home);
    expect(
      container.read(sessionControllerProvider).status,
      SessionStatus.authenticated,
    );
  });

  test(
    'should enter without syncing when the token is expired and offline',
    () async {
      givenSavedSession(expiresAt: expiredAt, isOnline: false);
      final container = createContainer();

      expect(await start(container), SplashRoute.home);
      expect(
        container.read(sessionControllerProvider).status,
        SessionStatus.expiredOffline,
      );
    },
  );

  test('should ask for unlock when biometrics is enabled', () async {
    givenSavedSession(
      expiresAt: validUntil,
      isOnline: true,
      biometricEnabled: true,
    );

    expect(await start(createContainer()), SplashRoute.biometric);
  });

  test('should end the session on a 401 response', () async {
    givenSavedSession(expiresAt: validUntil, isOnline: true);
    final container = createContainer();
    await start(container);

    sessionInvalid.add(null);
    await pumpEventQueue();

    expect(
      container.read(sessionControllerProvider).status,
      SessionStatus.unauthenticated,
    );
  });
}
