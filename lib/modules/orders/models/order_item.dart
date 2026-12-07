import 'package:field_orders/shared/utils/number_utils.dart';

/// Mesmas chaves na API e na tabela `order_items`.
class OrderItem {
  const OrderItem({
    required this.productUuid,
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    required this.position,
  });

  factory OrderItem.fromMap(Map<String, dynamic> map) => OrderItem(
    productUuid: map['product_uuid'] as String,
    productName: map['product_name'] as String,
    quantity: map['quantity'] as int,
    unitPrice: NumberUtils.parse(map['unit_price']),
    position: map['position'] as int,
  );

  final String productUuid;
  final String productName;
  final int quantity;

  /// A API manda string (`"18.90"`); aqui vira número.
  final num unitPrice;
  final int position;

  int get subtotalInCents => (unitPrice * 100).round() * quantity;

  Map<String, dynamic> toMap() => {
    'product_uuid': productUuid,
    'product_name': productName,
    'quantity': quantity,
    'unit_price': NumberUtils.toApi(unitPrice),
    'position': position,
  };

  OrderItem copyWith({int? quantity, num? unitPrice, int? position}) =>
      OrderItem(
        productUuid: productUuid,
        productName: productName,
        quantity: quantity ?? this.quantity,
        unitPrice: unitPrice ?? this.unitPrice,
        position: position ?? this.position,
      );

  @override
  String toString() =>
      'OrderItem(productUuid: $productUuid, productName: $productName, quantity: $quantity, unitPrice: $unitPrice, position: $position)';
}
