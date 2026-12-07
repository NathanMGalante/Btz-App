import 'package:field_orders/shared/utils/cnpj_input_formatter.dart';
import 'package:field_orders/shared/utils/phone_input_formatter.dart';
import 'package:field_orders/shared/utils/sku_input_formatter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TextEditingValue edit(
    TextInputFormatter formatter,
    String old,
    String text,
  ) => formatter.formatEditUpdate(
    TextEditingValue(text: old),
    TextEditingValue(text: text),
  );

  /// Digita [input] caractere a caractere e devolve o texto final.
  String typeAll(TextInputFormatter formatter, String input) {
    var text = '';
    for (final char in input.split('')) {
      text = edit(formatter, text, '$text$char').text;
    }
    return text;
  }

  group('CNPJ', () {
    final formatter = CnpjInputFormatter();

    test('digitação numérica e alfanumérica', () {
      expect(typeAll(formatter, '11222333000181'), '11.222.333/0001-81');
      expect(typeAll(formatter, '12abc34501de35'), '12.ABC.345/01DE-35');
    });

    test('colar com máscara, sobra e lixo', () {
      expect(
        edit(formatter, '', '11.222.333/0001-81999').text,
        '11.222.333/0001-81',
      );
      expect(
        edit(formatter, '', ' 12.abc.345/01de-35 ').text,
        '12.ABC.345/01DE-35',
      );
    });

    test('letra nos dígitos verificadores é ignorada', () {
      expect(typeAll(formatter, '12ABC34501DEX3'), '12.ABC.345/01DE-3');
    });

    test('backspace sobre separador apaga o caractere anterior', () {
      expect(
        edit(formatter, '11.222.333/0001-8', '11.222.333/0001-').text,
        '11.222.333/0001',
      );
      expect(edit(formatter, '11.', '11').text, '1');
    });
  });

  group('telefone', () {
    final formatter = PhoneInputFormatter();

    test('fixo e celular', () {
      expect(typeAll(formatter, '1123456789'), '(11) 2345-6789');
      expect(typeAll(formatter, '11987654321'), '(11) 98765-4321');
      expect(typeAll(formatter, '119876543210'), '(11) 98765-4321');
    });

    test('parciais', () {
      expect(typeAll(formatter, '1'), '(1');
      expect(typeAll(formatter, '113'), '(11) 3');
      expect(typeAll(formatter, '1123456'), '(11) 2345-6');
    });

    test('colar com máscara e backspace no hífen', () {
      expect(
        edit(formatter, '', '+55 (11) 98765-4321').text,
        '(55) 11987-6543',
      );
      expect(edit(formatter, '', '(11) 98765-4321').text, '(11) 98765-4321');
      expect(edit(formatter, '(11) 2345-6', '(11) 2345-').text, '(11) 2345');
      expect(edit(formatter, '(1', '(').text, '');
    });
  });

  test('SKU: maiúsculas, só caracteres aceitos, até 40', () {
    final formatter = SkuInputFormatter();
    expect(edit(formatter, '', 'fil-pei_1.5 kg/ç').text, 'FIL-PEI_1.5KG');
    expect(edit(formatter, '', 'A' * 45).text, 'A' * 40);
  });
}
