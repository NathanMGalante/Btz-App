import 'dart:async';

import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/settings_dao.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final userUuid = ref.watch(
      sessionControllerProvider.select((session) => session.user?.uuid),
    );
    if (userUuid != null) unawaited(_load(userUuid));
    return ThemeMode.system;
  }

  SettingsDao get _settings => ref.read(settingsDaoProvider);

  Future<void> set(ThemeMode mode) async {
    state = mode;
    final user = ref.read(sessionControllerProvider).user;
    if (user == null) return;
    await _settings.write(user.uuid, SettingsKeys.themeMode, mode.name);
  }

  Future<void> _load(String userUuid) async {
    final saved = await _settings.read(userUuid, SettingsKeys.themeMode);
    if (saved != null) state = ThemeMode.values.byName(saved);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);
