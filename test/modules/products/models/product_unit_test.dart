import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/models/product_unit.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('fromCode acha pela sigla da API; outra sigla vira null', () {
    expect(ProductUnit.fromCode('BOX'), ProductUnit.box);
    expect(ProductUnit.fromCode('un'), isNull);
    expect(ProductUnit.fromCode(null), isNull);
  });

  test('produto usa a sigla no payload e na linha', () {
    final product = Product.fromMap({
      'uuid': 'product-1',
      'sku': 'CAF-500',
      'name': 'Café',
      'unit': 'KG',
      'price': '18.90',
      'active': true,
      'created_at': '2026-12-03T00:00:00.000Z',
    });

    expect(product.unit, ProductUnit.kg);
    expect(product.toPayload()['unit'], 'KG');
    expect(product.price, 18.9);
    expect(product.toPayload()['price'], 18.9);
    expect(product.toRow()[ProductsTable.unit], 'KG');
    expect(
      product.copyWith(unit: ProductUnit.un).toRow()[ProductsTable.unit],
      'UN',
    );
  });
}
