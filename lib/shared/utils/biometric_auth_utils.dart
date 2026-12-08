import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:local_auth_darwin/local_auth_darwin.dart';

abstract final class BiometricAuthUtils {
  @visibleForTesting
  static LocalAuthentication auth = LocalAuthentication();

  static const _authMessages = [
    AndroidAuthMessages(
      signInTitle: 'Entrar com biometria',
      signInHint: 'Toque no sensor de digital',
      cancelButton: 'Cancelar',
    ),
    IOSAuthMessages(
      cancelButton: 'Cancelar',
      localizedFallbackTitle: 'Usar senha',
    ),
  ];

  static Future<bool> isAvailable() async =>
      await auth.canCheckBiometrics &&
      (await auth.getAvailableBiometrics()).isNotEmpty;

  static Future<bool> authenticate({
    String reason = 'Confirme sua identidade para entrar',
  }) async {
    try {
      return await auth.authenticate(
        localizedReason: reason,
        authMessages: _authMessages,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } on LocalAuthException {
      return false;
    }
  }
}
