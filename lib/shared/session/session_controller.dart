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

final biometricAvailabilityProvider = FutureProvider<bool>(
  (ref) => BiometricAuthUtils.isAvailable(),
);

class SessionController extends Notifier<SessionState> {
  late SecureStorageService _storage;
  late ConnectivityService _connectivity;

  @override
  SessionState build() {
    _storage = ref.watch(secureStorageProvider);
    _connectivity = ref.watch(connectivityServiceProvider);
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

  Future<bool> unlock() async {
    final user = state.user;
    if (state.status != SessionStatus.locked || user == null) return false;
    if (!await BiometricAuthUtils.authenticate()) return false;
    state = _unlocked(user, isExpired: state.isExpired);
    return true;
  }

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

  Future<void> signOut() async {
    await _clearToken();
    await _storage.deleteUser();
    state = const SessionState(status: SessionStatus.unauthenticated);
  }

  Future<bool> isBiometricEnabled(String userUuid) async {
    final settings = ref.read(settingsDaoProvider);
    final biometric = settings.read(userUuid, SettingsKeys.biometricEnabled);
    return await biometric == true.toString();
  }

  Future<void> _expire() async {
    await _clearToken();
    state = const SessionState(status: SessionStatus.unauthenticated);
  }

  Future<void> _clearToken() async {
    await _storage.deleteToken();
    await _storage.deleteExpiresAt();
  }

  Future<void> _onConnectivity(bool isOnline) async {
    final hasToken =
        state.status == SessionStatus.authenticated ||
        state.status == SessionStatus.expiredOffline ||
        state.status == SessionStatus.locked;
    if (!isOnline || !hasToken) return;
    if (_isExpired(await _storage.getExpiresAt())) await _expire();
  }

  SessionState _unlocked(User user, {required bool isExpired}) {
    final status = isExpired
        ? SessionStatus.expiredOffline
        : SessionStatus.authenticated;
    return SessionState(status: status, user: user, isExpired: isExpired);
  }

  static bool _isExpired(DateTime? expiresAt) =>
      expiresAt == null || !DateTime.now().isBefore(expiresAt);
}

final sessionControllerProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);
