import 'package:field_orders/modules/auth/auth_api.dart';
import 'package:field_orders/modules/auth/auth_state.dart';
import 'package:field_orders/modules/auth/models/logout_mode.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/settings_dao.dart';
import 'package:field_orders/shared/network/api_constants.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/utils/api_field_names.dart';
import 'package:field_orders/shared/utils/biometric_auth_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final envApiKeyProvider = Provider<String>((ref) => ApiConstants.apiKey);

final envApiBaseUrlProvider = Provider<String>((ref) => ApiConstants.baseUrl);

class AuthController extends Notifier<AuthState> {
  static const missingApiKeyMessage = 'Chave da API não configurada';
  static const missingBaseUrlMessage = 'URL da API não configurada';
  static const unexpectedErrorMessage =
      'Não foi possível entrar. Tente novamente.';

  AuthApi get _authApi => ref.read(authApiProvider);

  SessionController get _session =>
      ref.read(sessionControllerProvider.notifier);

  @override
  AuthState build() => const AuthState();

  Future<void> login({required String email, required String password}) async {
    state = const AuthState(isLoading: true);
    try {
      if (ref.read(envApiBaseUrlProvider).isEmpty) {
        state = const AuthState(errorMessage: missingBaseUrlMessage);
        return;
      }
      if (ref.read(envApiKeyProvider).isEmpty) {
        state = const AuthState(errorMessage: missingApiKeyMessage);
        return;
      }
      final response = await _authApi.login(
        email: email.trim(),
        password: password.trim(),
      );
      await _session.signIn(
        token: response.accessToken,
        expiresAt: response.expiresAt,
        user: response.user,
      );
      state = AuthState(
        shouldOfferBiometric: await _shouldOfferBiometric(response.user.uuid),
      );
    } on ApiException catch (error) {
      state = AuthState(errorMessage: ApiFieldNames.translate(error.message));
    } catch (_) {
      state = const AuthState(errorMessage: unexpectedErrorMessage);
    }
  }

  Future<int> prepareLogout() async {
    final user = ref.read(sessionControllerProvider).user;
    if (user == null) return 0;
    final sync = ref.read(syncControllerProvider.notifier);
    await sync.syncNow();
    await sync.pauseForLogout();
    try {
      final queue = ref.read(syncQueueDaoProvider);
      return await queue.countPendingOrders(user.uuid) +
          await ref.read(catalogSyncQueueDaoProvider).countPending(user.uuid);
    } catch (_) {
      await sync.resumeAfterLogout();
      rethrow;
    }
  }

  Future<void> cancelLogout() =>
      ref.read(syncControllerProvider.notifier).resumeAfterLogout();

  Future<void> logout({required LogoutMode mode}) async {
    final user = ref.read(sessionControllerProvider).user;
    if (mode == LogoutMode.wipe && user != null) {
      try {
        await ref.read(ordersDaoProvider).deleteOwnerData(user.uuid);
      } catch (_) {
        await cancelLogout();
        rethrow;
      }
    }
    try {
      await _authApi.logout().timeout(ApiConstants.logoutTimeout);
    } catch (_) {
      // Offline, lento ou token inválido: o servidor descarta o token sozinho; a saída local não espera.
    }
    try {
      await _session.signOut();
    } catch (_) {
      await cancelLogout();
      rethrow;
    }
    state = const AuthState();
  }

  Future<void> enableBiometric() => _setBiometric(true);

  Future<void> disableBiometric() => _setBiometric(false);

  Future<bool> confirmBiometric() => BiometricAuthUtils.authenticate(
    reason: 'Confirme para ativar a entrada com biometria',
  );

  Future<bool> _shouldOfferBiometric(String userUuid) async {
    final settings = ref.read(settingsDaoProvider);
    final answer = await settings.read(userUuid, SettingsKeys.biometricEnabled);
    if (answer != null) return false;
    ref.invalidate(biometricAvailabilityProvider);
    return ref.read(biometricAvailabilityProvider.future);
  }

  Future<void> _setBiometric(bool isEnabled) async {
    final user = ref.read(sessionControllerProvider).user;
    if (user == null) return;
    final settings = ref.read(settingsDaoProvider);
    await settings.write(
      user.uuid,
      SettingsKeys.biometricEnabled,
      isEnabled.toString(),
    );
    state = const AuthState();
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
