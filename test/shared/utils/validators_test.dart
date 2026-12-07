import 'package:field_orders/shared/utils/api_field_names.dart';
import 'package:field_orders/shared/utils/formatters.dart';
import 'package:field_orders/shared/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CNPJ', () {
    test('numérico válido, com e sem máscara', () {
      expect(Validators.isValidCnpj('11.222.333/0001-81'), isTrue);
      expect(Validators.isValidCnpj('11222333000181'), isTrue);
      expect(Validators.cnpj('11.222.333/0001-81'), isNull);
    });

    test('alfanumérico válido (padrão novo da Receita)', () {
      expect(Validators.isValidCnpj('12.ABC.345/01DE-35'), isTrue);
      expect(Validators.isValidCnpj('12abc34501de35'), isTrue);
    });

    test('dígito verificador errado, tamanho errado, letra no DV', () {
      expect(Validators.cnpj('11.222.333/0001-82'), 'CNPJ inválido');
      expect(Validators.cnpj('12.ABC.345/01DE-36'), 'CNPJ inválido');
      expect(Validators.cnpj('11.222.333/0001'), 'CNPJ inválido');
      expect(Validators.isValidCnpj('12ABC34501DEA5'), isFalse);
    });

    test('todos iguais e vazio', () {
      expect(Validators.cnpj('00.000.000/0000-00'), 'CNPJ inválido');
      expect(Validators.cnpj('11111111111111'), 'CNPJ inválido');
      expect(Validators.cnpj(''), Validators.requiredMessage);
    });

    test('Formatters.cnpj mascara alfanumérico', () {
      expect(Formatters.cnpj('12abc34501de35'), '12.ABC.345/01DE-35');
    });
  });

  test('texto obrigatório com mínimo e máximo', () {
    String? name(String value) => Validators.text(value, min: 2, max: 150);
    expect(name('  '), Validators.requiredMessage);
    expect(name(' A '), 'Mínimo de 2 caracteres');
    expect(name('AB'), isNull);
    expect(name('A' * 150), isNull);
    expect(name('A' * 151), 'Máximo de 150 caracteres');
  });

  test('e-mail', () {
    expect(Validators.email(''), 'Informe o e-mail');
    expect(Validators.email('joao@'), 'E-mail inválido');
    expect(Validators.email('joao@btz'), 'E-mail inválido');
    expect(Validators.email(' joao@btz.com.br '), isNull);
    expect(Validators.email('${'a' * 250}@b.co'), 'Máximo de 254 caracteres');
  });

  test('senha', () {
    expect(Validators.password(''), 'Informe a senha');
    expect(Validators.password('a' * 72), isNull);
    expect(Validators.password('a' * 73), 'Máximo de 72 caracteres');
  });

  test('telefone opcional com 10 ou 11 dígitos', () {
    expect(Validators.phone(''), isNull);
    expect(Validators.phone('(11) 2345-6789'), isNull);
    expect(Validators.phone('(11) 98765-4321'), isNull);
    expect(Validators.phone('(11) 2345-678'), isNotNull);
  });

  test('atributo da API traduzido na mensagem', () {
    expect(
      ApiFieldNames.translate('O valor selecionado para unit é inválido.'),
      'O valor selecionado para unidade é inválido.',
    );
    // Palavra que só contém o atributo não muda.
    expect(ApiFieldNames.translate('username'), 'username');
  });
}
