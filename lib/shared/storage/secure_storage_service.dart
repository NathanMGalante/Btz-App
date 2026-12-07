import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Único lugar onde token e sessão são persistidos (nunca SQLite/log).
class SecureStorageService {
  const SecureStorageService(this._storage);

  static const _token = 'auth_token';
  static const _expiresAt = 'auth_expires_at';
  static const _user = 'auth_user';

  final FlutterSecureStorage _storage;

  // Bearer da sessão atual.
  Future<String?> getToken() => _storage.read(key: _token);
  Future<void> setToken(String value) =>
      _storage.write(key: _token, value: value);
  Future<void> deleteToken() => _storage.delete(key: _token);

  /// Validade do token (`expires_at` do login), em UTC.
  Future<DateTime?> getExpiresAt() async {
    final raw = await _storage.read(key: _expiresAt);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> setExpiresAt(DateTime value) =>
      _storage.write(key: _expiresAt, value: value.toUtc().toIso8601String());
  Future<void> deleteExpiresAt() => _storage.delete(key: _expiresAt);

  /// Usuário logado como mapa JSON; o model fica no módulo de auth.
  Future<Map<String, dynamic>?> getUser() async {
    final raw = await _storage.read(key: _user);
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> setUser(Map<String, dynamic> value) =>
      _storage.write(key: _user, value: jsonEncode(value));
  Future<void> deleteUser() => _storage.delete(key: _user);
}
