import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/models/order_item.dart';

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

  final Customer? customer;
  final List<OrderItem> items;
  final bool isSaving;
  final String? error;

  final Map<String, num> previousPrices;

  final Set<String> unavailableProducts;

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
      'OrderFormState(customer: $customer, items: $items, isSaving: $isSaving, '
          'error: $error, previousPrices: $previousPrices, '
          'unavailableProducts: $unavailableProducts, '
          'skippedProducts: $skippedProducts)';
}
