import 'package:material_ui/material_ui.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';

/// Coluna do [MetricBlock]: rótulo discreto em cima, valor em negrito embaixo.
/// [valueStyle] troca o estilo do valor (ex.: código em Roboto Mono).
typedef Metric = ({String label, String value, TextStyle? valueStyle});

/// Bloco `surface-sunken` arredondado com colunas "rótulo / valor", uma linha
/// cada, com reticências quando não cabe.
class MetricBlock extends StatelessWidget {
  const MetricBlock(this.metrics, {this.valueLeading = const {}, super.key});

  final List<Metric> metrics;

  /// Widget antes do valor, por rótulo (ex.: ícone de não sincronizado).
  final Map<String, Widget> valueLeading;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final labelStyle = text.labelMedium?.copyWith(color: colors.inkMuted);
    final valueStyle = text.titleSmall?.copyWith(
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceSunken,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.lg,
        children: [
          for (final metric in metrics)
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    metric.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: labelStyle,
                  ),
                  Row(
                    children: [
                      if (valueLeading[metric.label] case final leading?) ...[
                        leading,
                        const SizedBox(width: AppSpacing.xs),
                      ],
                      Flexible(
                        child: Text(
                          metric.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: metric.valueStyle ?? valueStyle,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
