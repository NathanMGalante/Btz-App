import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class SyncStatusChip extends StatelessWidget {
  const SyncStatusChip({
    required this.status,
    this.showLabel = false,
    this.isSyncing = false,
    this.label,
    super.key,
  });

  final SyncStatus status;
  final bool showLabel;
  final bool isSyncing;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final (Color color, IconData icon) = switch (status) {
      SyncStatus.synced => (c.success, Icons.cloud_done_outlined),
      SyncStatus.pending => (c.warning, Icons.cloud_off_outlined),
      SyncStatus.conflict => (c.caution, Icons.sync_problem),
      SyncStatus.rejected => (c.danger, Icons.error_outline),
    };
    final iconWidget = isSyncing && status == SyncStatus.pending
        ? SizedBox.square(
            dimension: AppSizes.iconSmall,
            child: CircularProgressIndicator(
              strokeWidth: AppSizes.progressStrokeSmall,
              color: color,
            ),
          )
        : Icon(icon, size: AppSizes.iconSmall, color: color);
    final label = this.label ?? status.label;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: showLabel
            ? Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.xs,

                children: [
                  iconWidget,
                  Text(
                    label,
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
