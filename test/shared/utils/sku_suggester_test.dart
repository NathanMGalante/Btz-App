import 'package:field_orders/shared/utils/sku_suggester.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nome com peso vira prefixos + token', () {
    expect(
      SkuSuggester.suggest('Filé de Peito Frango Jaguá 1kg', 'KG'),
      'FIL-PEI-FRA-1KG',
    );
    expect(SkuSuggester.suggest('Açúcar Refinado 500 g', 'UN'), 'ACU-REF-500G');
  });

  test('peso decimal usa P no lugar do separador', () {
    expect(SkuSuggester.suggest('Queijo Prato 1,5kg', 'KG'), 'QUE-PRA-1P5KG');
    expect(SkuSuggester.suggest('Suco Uva 0.5 l', 'UN'), 'SUC-UVA-0P5L');
    expect(SkuSuggester.suggest('Arroz Branco 5kg', 'KG'), 'ARR-BRA-5KG');
  });

  test('embalagem antes do número', () {
    expect(SkuSuggester.suggest('Leite Integral cx 20', 'CX'), 'LEI-INT-CX20');
  });

  test('sem token usa a unidade; palavras curtas ficam inteiras', () {
    expect(SkuSuggester.suggest('Pão de Sal', 'UN'), 'PAO-SAL-UN');
  });

  test('sem letras não sugere', () {
    expect(SkuSuggester.suggest('', 'UN'), '');
    expect(SkuSuggester.suggest('123 de', 'UN'), '');
  });
}
