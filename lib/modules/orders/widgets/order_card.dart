import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/widgets/order_status_pill.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/currency_utils.dart';
import 'package:field_orders/shared/utils/formatters.dart';
import 'package:field_orders/shared/widgets/app_card.dart';
import 'package:field_orders/shared/widgets/metric_block.dart';
import 'package:field_orders/shared/widgets/sync_status_chip.dart';
import 'package:material_ui/material_ui.dart';

class OrderCard extends StatelessWidget {
  const OrderCard({
    required this.order,
    required this.onTap,
    this.showSeller = false,
    this.isSyncing = false,
    super.key,
  });

  final Order order;
  final VoidCallback onTap;

  final bool showSeller;
  final bool isSyncing;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final isConflict = order.syncStatus == SyncStatus.conflict;
    final sellerName = order.sellerName;
    final (statusColor, _) = OrderStatusPill.colorsOf(order, colors);

    return AppCard(
      onTap: onTap,
      borderColor: isConflict
          ? colors.cautionBorder
          : order.isRejected
          ? colors.dangerBorder
          : null,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppCardHeader(
              icon: Icons.receipt_long_outlined,
              title: order.customerName,
              subtitle: 'Criado em ${Formatters.dateTime(order.createdAt)}',
              trailing: SyncStatusChip(
                status: order.syncStatus,
                isSyncing: isSyncing,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            MetricBlock(
              valueTrailing: {
                if (OrderSendPendingIcon.appliesTo(order))
                  'Status': OrderSendPendingIcon(
                    order: order,
                    isSyncing: isSyncing,
                  ),
              },
              [
                (
                  label: 'Status',
                  value: order.status.label,
                  valueStyle: text.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
                (
                  label: 'Total',
                  value: CurrencyUtils.format(order.total),
                  valueStyle: null,
                ),
                if (showSeller && sellerName != null)
                  (label: 'Vendedor', value: sellerName, valueStyle: null),
              ],
            ),
            if (order.isCreatedOffline) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Novo, criado offline',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodySmall?.copyWith(color: colors.info),
              ),
            ],
            if (isConflict || order.isRejected) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                isConflict
                    ? 'Conflito · Toque para resolver'
                    : 'Erro: ${order.conflictReason ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.labelMedium?.copyWith(
                  color: isConflict ? colors.caution : colors.danger,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
