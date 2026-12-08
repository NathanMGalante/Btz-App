import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/widgets/app_card.dart';
import 'package:material_ui/material_ui.dart';

typedef CompareField = ({String label, String mine, String server});

class VersionCompare extends StatelessWidget {
  const VersionCompare({
    required this.fields,
    required this.mineSubtitle,
    this.serverSubtitle,
    super.key,
  });

  final List<CompareField> fields;
  final String mineSubtitle;
  final String? serverSubtitle;

  static const _sideBySideMinWidth = 600.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final mine = _VersionCard(
      title: 'Sua versão',
      subtitle: mineSubtitle,
      values: [for (final f in fields) (f.label, f.mine, f.mine != f.server)],
      borderColor: colors.brand,
    );
    final server = _VersionCard(
      title: 'Versão do servidor',
      subtitle: serverSubtitle,
      values: [for (final f in fields) (f.label, f.server, f.mine != f.server)],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const _DiffDot(),
            const SizedBox(width: AppSpacing.sm),
            Text(
              'Campos diferentes entre as versões',
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: colors.inkMuted),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        LayoutBuilder(
          builder: (context, constraints) =>
              constraints.maxWidth >= _sideBySideMinWidth
              ? IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.md,
                    children: [
                      Expanded(child: mine),
                      Expanded(child: server),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.md,
                  children: [mine, server],
                ),
        ),
      ],
    );
  }
}

class VersionCompareActions extends StatelessWidget {
  const VersionCompareActions({
    required this.primary,
    required this.secondary,
    super.key,
  });

  final Widget primary;
  final Widget secondary;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        constraints.maxWidth >= VersionCompare._sideBySideMinWidth
        ? Row(
            spacing: AppSpacing.md,
            children: [
              Expanded(child: secondary),
              Expanded(child: primary),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.sm,
            children: [primary, secondary],
          ),
  );
}

class _VersionCard extends StatelessWidget {
  const _VersionCard({
    required this.title,
    required this.subtitle,
    required this.values,
    this.borderColor,
  });

  final String title;
  final String? subtitle;

  final List<(String, String, bool)> values;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AppCard(
      borderColor: borderColor,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: text.titleMedium),
            if (subtitle != null)
              Text(
                subtitle!,
                style: text.bodySmall?.copyWith(
                  color: context.appColors.inkMuted,
                ),
              ),
            const SizedBox(height: AppSpacing.md),
            for (final (label, value, isDifferent) in values)
              _FieldRow(label: label, value: value, isDifferent: isDifferent),
          ],
        ),
      ),
    );
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({
    required this.label,
    required this.value,
    required this.isDifferent,
  });

  final String label;
  final String value;
  final bool isDifferent;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    return Semantics(
      label: isDifferent ? '$label diferente entre as versões' : null,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: AppSpacing.xs),
        padding: const EdgeInsets.all(AppSpacing.xs),
        decoration: BoxDecoration(
          color: isDifferent ? colors.cautionSoft : null,
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: AppSpacing.lg,
              child: isDifferent ? const _DiffDot() : null,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: text.labelMedium?.copyWith(color: colors.inkMuted),
                  ),
                  Text(
                    value,
                    style: text.bodyMedium?.copyWith(
                      fontWeight: isDifferent ? FontWeight.w700 : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DiffDot extends StatelessWidget {
  const _DiffDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSpacing.sm,
      height: AppSpacing.sm,
      margin: const EdgeInsets.only(top: AppSpacing.xs),
      decoration: BoxDecoration(
        color: context.appColors.caution,
        shape: BoxShape.circle,
      ),
    );
  }
}
