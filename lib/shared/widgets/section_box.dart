import 'package:material_ui/material_ui.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';

/// Grupo de informação com borda simples (padrão do cliente selecionado).
/// [title] opcional fica acima da borda, discreto.
class SectionBox extends StatelessWidget {
  const SectionBox({
    required this.child,
    this.title,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    super.key,
  });

  /// Linhas (ex.: [InfoRow]) separadas por divisores sutis, sem recuo extra.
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

  /// Linhas com [ListTile] já têm recuo próprio: use [EdgeInsets.zero].
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final title = this.title;
    // Material (não BoxDecoration) para o splash dos InkWell internos aparecer sobre o fundo.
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
