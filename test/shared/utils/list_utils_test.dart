import 'package:field_orders/shared/utils/list_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String fromMap(Map<String, dynamic> map) => map['name'] as String;

  test('converte cada mapa da lista', () {
    expect(
      ListUtils.map([
        {'name': 'a'},
        {'name': 'b'},
      ], fromMap),
      ['a', 'b'],
    );
  });

  test('null vira lista vazia', () {
    expect(ListUtils.map(null, fromMap), isEmpty);
  });
}
