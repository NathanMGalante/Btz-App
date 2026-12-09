import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class SectionBox extends StatelessWidget {
  const SectionBox({
    required this.child,
    this.title,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    super.key,
  });

  SectionBox.rows({required List<Widget> rows, this.title, super.key})
    : padding = EdgeInsets.zero,
      child = Column(
        children: [
          for (final (index, row) in rows.indexed) ...[
            if (index > 0) const Divider(height: AppSizes.borderWidth),
            row,
          ],
        ],
      );

  final Widget child;
  final String? title;

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final title = this.title;

    final box = Material(
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.border),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Padding(padding: padding, child: child),
    );
    if (title == null) return box;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Text(
            title,
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: colors.inkMuted),
          ),
        ),
        box,
      ],
    );
  }
}
