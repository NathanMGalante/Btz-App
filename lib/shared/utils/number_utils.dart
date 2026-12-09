abstract final class NumberUtils {
  static num parse(Object? value) =>
      value is num ? value : num.parse(value! as String);

  static String toApi(num value) => value.toStringAsFixed(2);
}
