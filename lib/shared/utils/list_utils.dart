abstract final class ListUtils {
  static List<T> map<T>(
    Object? list,
    T Function(Map<String, dynamic> map) fromMap,
  ) => [
    for (final item in (list as List<dynamic>?) ?? const [])
      fromMap(item as Map<String, dynamic>),
  ];
}
