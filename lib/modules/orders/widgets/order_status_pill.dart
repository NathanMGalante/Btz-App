import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/widgets/status_pill.dart';
import 'package:material_ui/material_ui.dart';

class OrderStatusPill extends StatelessWidget {
  const OrderStatusPill({required this.order, super.key});

  final Order order;

  static (Color, Color) colorsOf(Order order, AppColors colors) {
    final notAccepted =
        order.syncStatus != SyncStatus.synced &&
        order.status != OrderStatus.draft;
    if (order.syncStatus == SyncStatus.pending || notAccepted) {
      return (colors.warning, colors.warningSoft);
    }
    return switch (order.status) {
      OrderStatus.draft => (colors.offInk, colors.offBg),
      OrderStatus.sent => (colors.brandText, colors.brandSoft),
      OrderStatus.invoiced => (colors.success, colors.successSoft),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isPending = order.syncStatus == SyncStatus.pending;
    final (fg, bg) = colorsOf(order, context.appColors);
    return StatusPill(
      label: order.displayStatusLabel,
      foreground: fg,
      background: bg,
      icon: isPending ? Icons.cloud_off_outlined : null,
      iconTooltip: isPending ? 'Pendente de envio' : null,
    );
  }
}
