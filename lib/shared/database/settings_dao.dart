import 'package:field_orders/shared/database/database_tables.dart';
import 'package:sqflite/sqflite.dart';

/// Chaves aceitas em `app_settings`.
abstract final class SettingsKeys {
  static const String themeMode = 'theme_mode';
  static const String biometricEnabled = 'biometric_enabled';

  /// Último cliente escolhido na aba Pedidos (uuid).
  static const String lastCustomerUuid = 'last_customer_uuid';
}

/// Preferências por usuário. Nunca guardar token ou X-Api-Key aqui.
class SettingsDao {
  const SettingsDao(this._db);

  final Database _db;

  /// Valor de [key] para o usuário, ou null se nunca gravado.
  Future<String?> read(String ownerUserUuid, String key) async {
    final rows = await _db.query(
      AppSettingsTable.name,
      columns: [AppSettingsTable.value],
      where:
          '${AppSettingsTable.ownerUserUuid} = ? AND ${AppSettingsTable.key} = ?',
      whereArgs: [ownerUserUuid, key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first[AppSettingsTable.value] as String?;
  }

  /// Grava ou substitui [key] do usuário.
  Future<void> write(String ownerUserUuid, String key, String value) =>
      _db.insert(AppSettingsTable.name, {
        AppSettingsTable.ownerUserUuid: ownerUserUuid,
        AppSettingsTable.key: key,
        AppSettingsTable.value: value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

  /// Apaga [key] do usuário.
  Future<void> delete(String ownerUserUuid, String key) => _db.delete(
    AppSettingsTable.name,
    where:
        '${AppSettingsTable.ownerUserUuid} = ? AND ${AppSettingsTable.key} = ?',
    whereArgs: [ownerUserUuid, key],
  );
}
