import 'package:field_orders/shared/utils/number_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parse', () {
    test('aceita string da API, double e int', () {
      expect(NumberUtils.parse('18.90'), 18.9);
      expect(NumberUtils.parse(18.9), 18.9);
      expect(NumberUtils.parse(18), 18);
    });

    test('formato inesperado lança', () {
      expect(() => NumberUtils.parse('abc'), throwsFormatException);
      expect(() => NumberUtils.parse(null), throwsA(isA<TypeError>()));
    });
  });

  test('toApi com 2 casas e ponto', () {
    expect(NumberUtils.toApi(18.9), '18.90');
    expect(NumberUtils.toApi(18), '18.00');
    expect(NumberUtils.toApi(0.1 + 0.2), '0.30');
  });
}
