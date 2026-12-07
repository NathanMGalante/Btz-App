import 'package:material_ui/material_ui.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';

/// Pílula de status: fundo soft da cor semântica, ícone opcional e texto
/// (nunca só cor). [iconTooltip] explica o ícone para toque longo e leitor.
class StatusPill extends StatelessWidget {
  const StatusPill({
    required this.label,
    required this.foreground,
    required this.background,
    this.icon,
    this.iconTooltip,
    super.key,
  });

  final String label;
  final Color foreground;
  final Color background;
  final IconData? icon;
  final String? iconTooltip;

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    final iconTooltip = this.iconTooltip;
    Widget? leading = icon == null
        ? null
        : Icon(
            icon,
            size: AppSizes.iconSmall,
            color: foreground,
            semanticLabel: iconTooltip,
          );
    if (leading != null && iconTooltip != null) {
      leading = Tooltip(message: iconTooltip, child: leading);
    }
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[
            leading,
            const SizedBox(width: AppSpacing.xs),
          ],
          Text(
            label,
            maxLines: 1,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: foreground),
          ),
        ],
      ),
    );
  }
}
