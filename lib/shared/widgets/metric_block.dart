import 'package:material_ui/material_ui.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';

typedef Metric = ({String label, String value, TextStyle? valueStyle});

class MetricBlock extends StatelessWidget {
  const MetricBlock(
    this.metrics, {
    this.valueLeading = const {},
    this.valueTrailing = const {},
    super.key,
  });

  final List<Metric> metrics;

  final Map<String, Widget> valueLeading;
  final Map<String, Widget> valueTrailing;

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
                    spacing: AppSpacing.xs,
                    children: [
                      ?valueLeading[metric.label],
                      Flexible(
                        child: Text(
                          metric.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: metric.valueStyle ?? valueStyle,
                        ),
                      ),
                      ?valueTrailing[metric.label],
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
