import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureStorageService {
  const SecureStorageService(this._storage);

  static const _token = 'auth_token';
  static const _expiresAt = 'auth_expires_at';
  static const _user = 'auth_user';

  final FlutterSecureStorage _storage;

  Future<String?> getToken() => _storage.read(key: _token);
  Future<void> setToken(String value) =>
      _storage.write(key: _token, value: value);
  Future<void> deleteToken() => _storage.delete(key: _token);

  Future<DateTime?> getExpiresAt() async {
    final raw = await _storage.read(key: _expiresAt);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> setExpiresAt(DateTime value) =>
      _storage.write(key: _expiresAt, value: value.toUtc().toIso8601String());
  Future<void> deleteExpiresAt() => _storage.delete(key: _expiresAt);

  Future<Map<String, dynamic>?> getUser() async {
    final raw = await _storage.read(key: _user);
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> setUser(Map<String, dynamic> value) =>
      _storage.write(key: _user, value: jsonEncode(value));
  Future<void> deleteUser() => _storage.delete(key: _user);
}
