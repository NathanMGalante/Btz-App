import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/formatters.dart';
import 'package:field_orders/shared/utils/phone_input_formatter.dart';
import 'package:field_orders/shared/widgets/app_card.dart';
import 'package:field_orders/shared/widgets/metric_block.dart';
import 'package:field_orders/shared/widgets/sync_status_chip.dart';

/// Item da lista de clientes: razão social e cidade/UF com o indicador de
/// sync; CNPJ e telefone no bloco de métricas. Conflito e erro ganham uma linha curta.
class CustomerCard extends StatelessWidget {
  const CustomerCard({required this.customer, this.onTap, super.key});

  final Customer customer;
  final VoidCallback? onTap;

  static final _phoneFormatter = PhoneInputFormatter();

  @override
  Widget build(BuildContext context) {
    final location = [
      customer.city,
      customer.state,
    ].whereType<String>().join('/');
    final phone = customer.phone ?? '';
    return AppCard(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            AppCardHeader(
              icon: Icons.storefront_outlined,
              title: customer.name,
              subtitle: location,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SyncStatusChip(status: customer.syncStatus),
                  if (onTap != null)
                    Icon(
                      Icons.chevron_right,
                      color: context.appColors.inkMuted,
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            MetricBlock([
              (
                label: 'CNPJ',
                value: Formatters.cnpj(customer.document),
                valueStyle: null,
              ),
              (
                label: 'Telefone',
                value: phone.isEmpty
                    ? '—'
                    : _phoneFormatter.mask(_phoneFormatter.normalize(phone)),
                valueStyle: null,
              ),
            ]),
            if (customer.syncStatus
                case SyncStatus.conflict || SyncStatus.rejected) ...[
              const SizedBox(height: AppSpacing.sm),
              // Linha curta: o motivo completo fica no detalhe.
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  customer.syncStatus == SyncStatus.conflict
                      ? 'Conflito · Toque para resolver'
                      : 'Erro: ${customer.conflictReason ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: customer.syncStatus == SyncStatus.conflict
                        ? context.appColors.caution
                        : context.appColors.danger,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
