import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/models/order_filter.dart';

/// Cliente escolhido e filtro de status da aba Pedidos.
class OrdersState {
  const OrdersState({this.customer, this.statusFilter});

  /// `null` = nenhum cliente escolhido ainda: a lista não carrega.
  final Customer? customer;

  /// `null` = todos os pedidos.
  final OrderFilter? statusFilter;

  @override
  String toString() =>
      'OrdersState(customer: $customer, statusFilter: $statusFilter)';
}
