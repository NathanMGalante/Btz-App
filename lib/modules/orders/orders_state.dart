import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/models/order_filter.dart';

class OrdersState {
  const OrdersState({this.customer, this.statusFilter});

  final Customer? customer;

  final OrderFilter? statusFilter;

  @override
  String toString() =>
      'OrdersState(customer: $customer, statusFilter: $statusFilter)';
}
