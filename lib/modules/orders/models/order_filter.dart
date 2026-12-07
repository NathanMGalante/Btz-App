import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/shared/models/sync_status.dart';

/// Chips da aba Pedidos (além de "Todos"). Pendente junta o que ainda não
/// chegou ao servidor como está; Enviado e Faturado só mostram sincronizados.
enum OrderFilter {
  draft(OrderStatus.draft, []),
  pending(null, [SyncStatus.pending, SyncStatus.conflict]),
  sent(OrderStatus.sent, [SyncStatus.synced]),
  invoiced(OrderStatus.invoiced, [SyncStatus.synced]);

  const OrderFilter(this.status, this.syncStatuses);

  /// `null` = qualquer status.
  final OrderStatus? status;

  /// Vazio = qualquer situação de sync.
  final List<SyncStatus> syncStatuses;

  String get label => status?.label ?? SyncStatus.pending.label;
}
