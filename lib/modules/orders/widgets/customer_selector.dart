import 'package:material_ui/material_ui.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/formatters.dart';
import 'package:field_orders/shared/widgets/section_box.dart';

/// Cliente escolhido fora de listagem: borda simples e "Trocar" compacto.
/// Sem cliente ([name] nulo), convida a escolher.
class CustomerSelector extends StatelessWidget {
  const CustomerSelector({
    required this.name,
    required this.onTap,
    this.document,
    super.key,
  });

  final String? name;

  /// CNPJ sem máscara.
  final String? document;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final name = this.name;
    final document = this.document;
    return SectionBox(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Icon(Icons.storefront_outlined, color: colors.brandText),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name ?? 'Nenhum cliente',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (document != null)
                  Text(
                    Formatters.cnpj(document),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.code(colors.inkMuted),
                  ),
              ],
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: onTap,
            child: Text(name == null ? 'Escolher' : 'Trocar'),
          ),
        ],
      ),
    );
  }
}
