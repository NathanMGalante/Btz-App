import 'package:field_orders/shared/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('should accept a valid CNPJ with and without mask', () {
    expect(Validators.cnpj('11.222.333/0001-81'), isNull);
    expect(Validators.cnpj('11222333000181'), isNull);
    expect(Validators.cnpj('12.ABC.345/01DE-35'), isNull);
  });

  test('should reject an invalid CNPJ', () {
    expect(Validators.cnpj('11.222.333/0001-82'), 'CNPJ inválido');
    expect(Validators.cnpj('00.000.000/0000-00'), 'CNPJ inválido');
    expect(Validators.cnpj(''), Validators.requiredMessage);
  });

  test('should validate e-mail addresses', () {
    expect(Validators.email(''), 'Informe o e-mail');
    expect(Validators.email('joao@btz'), 'E-mail inválido');
    expect(Validators.email('joao@btz.com.br'), isNull);
  });
}
