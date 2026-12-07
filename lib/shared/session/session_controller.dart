import 'dart:async';

import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/settings_dao.dart';
import 'package:field_orders/shared/providers/core_providers.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:field_orders/shared/session/session_status.dart';
import 'package:field_orders/shared/storage/secure_storage_service.dart';
import 'package:field_orders/shared/utils/biometric_auth_utils.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Se o aparelho tem biometria pronta; `ref.invalidate` reavalia (ex.: digital
/// cadastrada com o app aberto).
final biometricAvailabilityProvider = FutureProvider<bool>(
  (ref) => BiometricAuthUtils.isAvailable(),
);

/// Dono da sessão: decide a partida, login, logout, biometria e expiração
/// (401 ou token vencido ao voltar a internet).
class SessionController extends Notifier<SessionState> {
  late SecureStorageService _storage;
  late ConnectivityService _connectivity;

  @override
  SessionState build() {
    _storage = ref.watch(secureStorageProvider);
    _connectivity = ref.watch(connectivityServiceProvider);

    // 401 em qualquer chamada autenticada derruba a sessão.
    final sessionInvalid = ref
        .watch(restClientProvider)
        .onSessionInvalid
        .listen((_) => _expire());
    final connectivity = _connectivity.onStatusChange.listen(_onConnectivity);
    ref.onDispose(() {
      sessionInvalid.cancel();
      connectivity.cancel();
    });

    return const SessionState(status: SessionStatus.loading);
  }

  /// Decide a sessão de partida (regras 1–4 da spec).
  Future<void> start() async {
    final token = await _storage.getToken();
    final userMap = await _storage.getUser();
    if (token == null || userMap == null) {
      state = const SessionState(status: SessionStatus.unauthenticated);
      return;
    }

    final isExpired = _isExpired(await _storage.getExpiresAt());
    if (isExpired && await _connectivity.isOnline()) {
      await _expire();
      return;
    }

    final user = User.fromMap(userMap);
    // Biometria removida do aparelho: ignora a preferência e segue como se
    // estivesse desativada (volta a valer se a digital for cadastrada).
    if (!await isBiometricEnabled(user.uuid) ||
        !await ref.read(biometricAvailabilityProvider.future)) {
      state = _unlocked(user, isExpired: isExpired);
      return;
    }
    state = SessionState(
      status: SessionStatus.locked,
      user: user,
      isExpired: isExpired,
    );
  }

  /// Desbloqueia com biometria a sessão restaurada; false se negou.
  Future<bool> unlock() async {
    final user = state.user;
    if (state.status != SessionStatus.locked || user == null) return false;
    if (!await BiometricAuthUtils.authenticate()) return false;
    state = _unlocked(user, isExpired: state.isExpired);
    return true;
  }

  /// Guarda token, validade e usuário do login e libera o app.
  Future<void> signIn({
    required String token,
    required DateTime expiresAt,
    required User user,
  }) async {
    await _storage.setToken(token);
    await _storage.setExpiresAt(expiresAt);
    await _storage.setUser(user.toMap());
    state = SessionState(status: SessionStatus.authenticated, user: user);
  }

  /// Apaga só credenciais; SQLite e fila de sync ficam.
  Future<void> signOut() async {
    await _clearToken();
    await _storage.deleteUser();
    state = const SessionState(status: SessionStatus.unauthenticated);
  }

  /// Usuário ativou a biometria no Perfil ou após o 1º login.
  Future<bool> isBiometricEnabled(String userUuid) async =>
      await ref
          .read(settingsDaoProvider)
          .read(userUuid, SettingsKeys.biometricEnabled) ==
      true.toString();

  /// Token não vale mais: apaga e manda ao login.
  Future<void> _expire() async {
    await _clearToken();
    state = const SessionState(status: SessionStatus.unauthenticated);
  }

  /// Remove token e validade; usuário fica para o próximo login.
  Future<void> _clearToken() async {
    await _storage.deleteToken();
    await _storage.deleteExpiresAt();
  }

  /// Voltou a internet com token vencido: encerra a sessão.
  Future<void> _onConnectivity(bool isOnline) async {
    final hasToken =
        state.status == SessionStatus.authenticated ||
        state.status == SessionStatus.expiredOffline ||
        state.status == SessionStatus.locked;
    if (!isOnline || !hasToken) return;
    if (_isExpired(await _storage.getExpiresAt())) await _expire();
  }

  /// Sessão liberada; vencida offline continua sem sync.
  SessionState _unlocked(User user, {required bool isExpired}) => SessionState(
    status: isExpired
        ? SessionStatus.expiredOffline
        : SessionStatus.authenticated,
    user: user,
    isExpired: isExpired,
  );

  /// Sem validade gravada conta como vencido.
  static bool _isExpired(DateTime? expiresAt) =>
      expiresAt == null || !DateTime.now().isBefore(expiresAt);
}

final sessionControllerProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);
