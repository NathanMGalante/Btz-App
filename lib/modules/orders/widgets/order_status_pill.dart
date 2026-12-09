import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/widgets/status_pill.dart';
import 'package:material_ui/material_ui.dart';

class OrderStatusPill extends StatelessWidget {
  const OrderStatusPill({required this.order, super.key});

  final Order order;

  static (Color, Color) colorsOf(Order order, AppColors colors) =>
      switch (order.status) {
        OrderStatus.draft => (colors.offInk, colors.offBg),
        OrderStatus.sent => (colors.brandText, colors.brandSoft),
        OrderStatus.invoiced => (colors.success, colors.successSoft),
      };

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = colorsOf(order, context.appColors);
    return StatusPill(
      label: order.status.label,
      foreground: fg,
      background: bg,
    );
  }
}

class OrderSendPendingIcon extends StatelessWidget {
  const OrderSendPendingIcon({
    required this.order,
    this.isSyncing = false,
    super.key,
  });

  final Order order;
  final bool isSyncing;

  static bool appliesTo(Order order) =>
      order.status == OrderStatus.sent &&
      order.syncStatus == SyncStatus.pending;

  @override
  Widget build(BuildContext context) {
    final color = context.appColors.warning;
    return Semantics(
      label: 'Aguardando envio',
      excludeSemantics: true,
      child: Tooltip(
        message: 'Aguardando envio',
        child: isSyncing
            ? SizedBox.square(
                dimension: AppSizes.iconSmall,
                child: CircularProgressIndicator(
                  strokeWidth: AppSizes.progressStrokeSmall,
                  color: color,
                ),
              )
            : Icon(Icons.hourglass_top, size: AppSizes.iconSmall, color: color),
      ),
    );
  }
}
