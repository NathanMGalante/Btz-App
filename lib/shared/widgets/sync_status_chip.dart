import 'package:material_ui/material_ui.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';

/// Indicador de sync (R7): ícone + cor, com a palavra no tooltip e no leitor
/// de tela; [showLabel] mostra também a palavra, discreta, ao lado do ícone.
class SyncStatusChip extends StatelessWidget {
  const SyncStatusChip({
    required this.status,
    this.showLabel = false,
    super.key,
  });

  final SyncStatus status;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final (Color color, IconData icon) = switch (status) {
      SyncStatus.synced => (c.success, Icons.cloud_done_outlined),
      SyncStatus.pending => (c.warning, Icons.cloud_off_outlined),
      SyncStatus.conflict => (c.caution, Icons.sync_problem),
      SyncStatus.rejected => (c.danger, Icons.error_outline),
    };
    final iconWidget = Icon(icon, size: AppSizes.iconSmall, color: color);
    return Semantics(
      label: status.label,
      excludeSemantics: true,
      child: Tooltip(
        message: status.label,
        child: showLabel
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  iconWidget,
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    status.label,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: color),
                  ),
                ],
              )
            : iconWidget,
      ),
    );
  }
}
