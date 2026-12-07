import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/auth/auth_controller.dart';
import 'package:field_orders/modules/auth/models/logout_mode.dart';
import 'package:field_orders/shared/providers/theme_mode_controller.dart';
import 'package:field_orders/shared/session/session_controller.dart';

/// Preferências do Perfil. Estado = biometria ligada para o usuário logado;
/// tema, biometria e sair delegam aos donos já existentes.
class ProfileController extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final user = ref.watch(sessionControllerProvider.select((s) => s.user));
    if (user == null) return false;
    return ref
        .read(sessionControllerProvider.notifier)
        .isBiometricEnabled(user.uuid);
  }

  Future<void> setThemeMode(ThemeMode mode) =>
      ref.read(themeModeProvider.notifier).set(mode);

  /// Ativar pede a biometria uma vez: não liga o que não dá para usar.
  Future<void> setBiometric(bool isEnabled) async {
    final auth = ref.read(authControllerProvider.notifier);
    if (isEnabled && !await auth.confirmBiometric()) return;
    await (isEnabled ? auth.enableBiometric() : auth.disableBiometric());
    state = AsyncData(isEnabled);
  }

  /// Sincroniza se der e devolve quantos pedidos ainda não foram enviados.
  Future<int> prepareLogout() =>
      ref.read(authControllerProvider.notifier).prepareLogout();

  /// Ficou: o sync pausado pelo [prepareLogout] volta a enviar.
  Future<void> cancelLogout() =>
      ref.read(authControllerProvider.notifier).cancelLogout();

  Future<void> logout(LogoutMode mode) =>
      ref.read(authControllerProvider.notifier).logout(mode: mode);
}

final profileControllerProvider =
    AsyncNotifierProvider.autoDispose<ProfileController, bool>(
      ProfileController.new,
    );
