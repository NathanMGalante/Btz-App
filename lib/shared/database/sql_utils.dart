abstract final class SqlUtils {
  static const String likeEscape = r"ESCAPE '\'";

  static final _likeWildcards = RegExp(r'[\\%_]');

  static String containsPattern(String text) =>
      '%${text.replaceAllMapped(_likeWildcards, (m) => '\\${m[0]}')}%';
}
