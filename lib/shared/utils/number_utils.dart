/// Conversão de valores numéricos entre API, SQLite e app.
abstract final class NumberUtils {
  /// Valor vindo da API (`"18.90"`) ou do SQLite (número ou texto).
  /// Formato inesperado lança, como os casts dos models.
  static num parse(Object? value) =>
      value is num ? value : num.parse(value! as String);

  /// `18.9` → `"18.90"` (formato decimal da API).
  static String toApi(num value) => value.toStringAsFixed(2);
}
