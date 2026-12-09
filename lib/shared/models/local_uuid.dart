import 'dart:math';

abstract final class LocalUuid {
  static const String prefix = 'local-';
  static final _random = Random.secure();

  static String generate() =>
      '$prefix${List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';

  static bool isLocal(String uuid) => uuid.startsWith(prefix);
}
