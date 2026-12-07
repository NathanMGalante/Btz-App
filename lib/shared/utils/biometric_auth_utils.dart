import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:local_auth_darwin/local_auth_darwin.dart';

/// Biometria do aparelho via `local_auth`, com textos em pt-BR.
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

  /// Sensor presente e algo cadastrado: só então dá para ativar.
  static Future<bool> isAvailable() async =>
      await auth.canCheckBiometrics &&
      (await auth.getAvailableBiometrics()).isNotEmpty;

  /// `false` quando o usuário cancela ou a biometria falha/está bloqueada.
  static Future<bool> authenticate({
    String reason = 'Confirme sua identidade para entrar',
  }) async {
    try {
      return await auth.authenticate(
        localizedReason: reason,
        authMessages: _authMessages,
        // Só digital/rosto: PIN do aparelho não destrava o app.
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } on LocalAuthException {
      return false;
    }
  }
}
