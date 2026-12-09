import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/currency_utils.dart';
import 'package:field_orders/shared/widgets/app_card.dart';
import 'package:field_orders/shared/widgets/metric_block.dart';
import 'package:field_orders/shared/widgets/status_pill.dart';
import 'package:field_orders/shared/widgets/sync_status_chip.dart';

class ProductCard extends StatelessWidget {
  const ProductCard({
    required this.product,
    this.onTap,
    this.isSyncing = false,
    super.key,
  });

  final Product product;
  final VoidCallback? onTap;
  final bool isSyncing;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final price = CurrencyUtils.format(product.price);
    final unit = product.unit?.code ?? '';
    final label = [
      product.name,
      product.sku,
      '$price / $unit',
      if (!product.isActive) 'Inativo',
      product.syncStatus.label,
    ].where((part) => part.trim().isNotEmpty).join(' · ');
    return AppCard(
      onTap: onTap,
      child: Semantics(
        label: label,
        button: onTap != null,
        onTap: onTap,
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            children: [
              AppCardHeader(
                icon: Icons.inventory_2_outlined,
                title: product.name,
                subtitle: product.sku,
                subtitleStyle: AppTheme.code(colors.inkMuted),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppSpacing.sm,
                  children: [
                    if (!product.isActive)
                      StatusPill(
                        label: 'Inativo',
                        foreground: colors.offInk,
                        background: colors.offBg,
                      ),
                    SyncStatusChip(
                      status: product.syncStatus,
                      isSyncing: isSyncing,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              MetricBlock([
                (label: 'Unidade', value: unit, valueStyle: null),
                (label: 'Preço', value: price, valueStyle: null),
              ]),
              if (product.syncStatus
                  case SyncStatus.conflict || SyncStatus.rejected) ...[
                const SizedBox(height: AppSpacing.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    product.syncStatus == SyncStatus.conflict
                        ? 'Conflito · Toque para resolver'
                        : 'Erro: ${product.conflictReason ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: product.syncStatus == SyncStatus.conflict
                          ? context.appColors.caution
                          : context.appColors.danger,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
