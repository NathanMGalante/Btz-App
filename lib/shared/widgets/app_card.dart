import 'package:material_ui/material_ui.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';

/// Card padrão do app: fundo `surface`, contorno fino `border` e sombra quase
/// imperceptível. No escuro a `surface` fica um degrau acima do fundo e o
/// contorno separa o card.
class AppCard extends StatelessWidget {
  const AppCard({required this.child, this.onTap, this.borderColor, super.key});

  final Widget child;

  /// Toque no card inteiro (ripple recortado no raio). Filhos com toque
  /// próprio, como `ListTile`, dispensam.
  final VoidCallback? onTap;

  /// Contorno de destaque (ex.: conflito) no lugar do `border` padrão.
  final Color? borderColor;

  static final _radius = BorderRadius.circular(AppRadius.lg);

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: _radius,
        boxShadow: [
          BoxShadow(
            color: colors.cardShadow,
            blurRadius: AppSizes.cardShadowBlur,
            offset: const Offset(0, AppSizes.cardShadowOffsetY),
          ),
        ],
      ),
      child: Material(
        color: colors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: _radius,
          side: BorderSide(
            color: borderColor ?? colors.border,
            width: AppSizes.borderWidth,
          ),
        ),
        child: onTap == null ? child : InkWell(onTap: onTap, child: child),
      ),
    );
  }
}

/// Ícone do card num quadrado arredondado `brandSoft` com contorno `border`.
class AppCardIcon extends StatelessWidget {
  const AppCardIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      width: AppSizes.cardIconBox,
      height: AppSizes.cardIconBox,
      decoration: BoxDecoration(
        color: colors.brandSoft,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Icon(icon, size: AppSizes.icon, color: colors.brandText),
    );
  }
}

/// Cabeçalho dos cards: ícone · título em negrito e subtítulo discreto, uma
/// linha cada · [trailing] à direita (pílula de status, seta).
class AppCardHeader extends StatelessWidget {
  const AppCardHeader({
    required this.icon,
    required this.title,
    this.subtitle,
    this.subtitleStyle,
    this.trailing,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// Estilo do subtítulo; padrão `bodyMedium` em `inkMuted`.
  final TextStyle? subtitleStyle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final subtitle = this.subtitle;
    return Row(
      children: [
        AppCardIcon(icon),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (subtitle != null && subtitle.isNotEmpty)
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      subtitleStyle ??
                      text.bodyMedium?.copyWith(
                        color: context.appColors.inkMuted,
                      ),
                ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.sm),
          trailing!,
        ],
      ],
    );
  }
}
