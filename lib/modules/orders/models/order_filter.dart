import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/shared/models/sync_status.dart';

enum OrderFilter {
  draft(OrderStatus.draft, []),
  pending(null, [SyncStatus.pending, SyncStatus.conflict]),
  sent(OrderStatus.sent, [SyncStatus.synced]),
  invoiced(OrderStatus.invoiced, [SyncStatus.synced]);

  const OrderFilter(this.status, this.syncStatuses);

  final OrderStatus? status;

  final List<SyncStatus> syncStatuses;

  String get label => status?.label ?? SyncStatus.pending.label;
}
