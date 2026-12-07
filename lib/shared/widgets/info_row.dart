import 'package:material_ui/material_ui.dart';
import 'package:field_orders/shared/theme/app_colors.dart';

/// Linha rotulada das telas de detalhe: rótulo discreto em cima, valor
/// embaixo. Com [onTap] a linha é tocável (ex.: copiar o valor).
class InfoRow extends StatelessWidget {
  const InfoRow({
    required this.label,
    required this.value,
    this.valueStyle,
    this.onTap,
    super.key,
  });

  final String label;
  final String value;

  /// Estilo do valor; padrão `bodyLarge`.
  final TextStyle? valueStyle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListTile(
      title: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: text.labelMedium?.copyWith(color: context.appColors.inkMuted),
      ),
      subtitle: Text(value, style: valueStyle ?? text.bodyLarge),
      onTap: onTap,
    );
  }
}
