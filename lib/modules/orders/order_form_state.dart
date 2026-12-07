import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/models/order_item.dart';

/// Estado do formulário de pedido.
class OrderFormState {
  const OrderFormState({
    this.customer,
    this.items = const [],
    this.isSaving = false,
    this.error,
    this.previousPrices = const {},
    this.unavailableProducts = const {},
    this.skippedProducts = 0,
  });

  /// Cliente escolhido no picker; na edição, nulo até o usuário trocar.
  final Customer? customer;
  final List<OrderItem> items;
  final bool isSaving;
  final String? error;

  /// Na edição: preço gravado no pedido dos itens que mudaram de preço,
  /// por uuid do produto (o PUT reprecifica com o preço atual).
  final Map<String, num> previousPrices;

  /// Na edição: produtos fora do cache ou inativos; o servidor vai recusar.
  final Set<String> unavailableProducts;

  /// Ao repetir: itens do pedido original que ficaram de fora (produto fora
  /// do cache ou inativo).
  final int skippedProducts;

  OrderFormState copyWith({
    Customer? customer,
    List<OrderItem>? items,
    bool? isSaving,
    String? error,
    bool shouldClearError = false,
    Map<String, num>? previousPrices,
    Set<String>? unavailableProducts,
    int? skippedProducts,
  }) => OrderFormState(
    customer: customer ?? this.customer,
    items: items ?? this.items,
    isSaving: isSaving ?? this.isSaving,
    error: shouldClearError ? null : error ?? this.error,
    previousPrices: previousPrices ?? this.previousPrices,
    unavailableProducts: unavailableProducts ?? this.unavailableProducts,
    skippedProducts: skippedProducts ?? this.skippedProducts,
  );

  @override
  String toString() =>
      'OrderFormState(customer: $customer, items: $items, isSaving: $isSaving, error: $error, previousPrices: $previousPrices, unavailableProducts: $unavailableProducts, skippedProducts: $skippedProducts)';
}
