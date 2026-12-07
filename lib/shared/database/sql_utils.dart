/// Ajudas para busca com `LIKE` sempre parametrizada.
abstract final class SqlUtils {
  /// Cláusula para `LIKE ?` com o argumento vindo de [containsPattern].
  static const String likeEscape = r"ESCAPE '\'";

  // `%`, `_` e `\` digitados viram literais, não curingas.
  static final _likeWildcards = RegExp(r'[\\%_]');

  /// Padrão `LIKE` que encontra [text] em qualquer posição, sem curingas do usuário.
  static String containsPattern(String text) =>
      '%${text.replaceAllMapped(_likeWildcards, (m) => '\\${m[0]}')}%';
}
