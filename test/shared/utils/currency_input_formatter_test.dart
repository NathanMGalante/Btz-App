import 'package:field_orders/shared/utils/currency_input_formatter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final formatter = CurrencyInputFormatter();

  TextEditingValue type(TextEditingValue old, String text) =>
      formatter.formatEditUpdate(old, TextEditingValue(text: text));

  test('dígitos preenchem da direita para a esquerda', () {
    var value = const TextEditingValue(text: '0,00');
    final expected = [
      '0,01',
      '0,12',
      '1,23',
      '12,34',
      '123,45',
      '1.234,56',
      '12.345,67',
    ];
    for (var i = 0; i < expected.length; i++) {
      value = type(value, '${value.text}${i + 1}');
      expect(value.text, expected[i]);
      expect(value.selection.baseOffset, value.text.length);
    }
  });

  test('backspace tira o último dígito', () {
    final value = type(const TextEditingValue(text: '1.234,56'), '1.234,5');
    expect(value.text, '123,45');
    expect(type(value, '0,0').text, '0,00');
  });

  test('ignora não dígitos e limite de dígitos', () {
    expect(type(TextEditingValue.empty, '1a2').text, '0,12');
    final full = type(TextEditingValue.empty, '9999999999');
    expect(full.text, '99.999.999,99');
    expect(type(full, '${full.text}1'), full);
  });

  test('preço mínimo 0,01', () {
    expect(CurrencyInputFormatter.validate('0,00'), 'Preço mínimo R\$ 0,01');
    expect(CurrencyInputFormatter.validate('0,01'), isNull);
  });

  test('conversão com número', () {
    expect(CurrencyInputFormatter.fromValue(18.9), '18,90');
    expect(CurrencyInputFormatter.fromValue(null), '0,00');
    expect(CurrencyInputFormatter.toValue('1.234,56'), 1234.56);
    expect(CurrencyInputFormatter.toValue('0,00'), 0);
  });
}
