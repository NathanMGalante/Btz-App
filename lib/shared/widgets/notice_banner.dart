import 'package:material_ui/material_ui.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';

/// Cor do aviso: informativo (offline) ou alerta (sessão expirada).
enum NoticeType { info, warning }

/// Faixa de aviso (ex.: "Você está offline", sessão expirada).
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({
    required this.message,
    super.key,
    this.type = NoticeType.info,
    this.action,
  });

  final String message;
  final NoticeType type;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final (Color fg, Color bg, Color border, IconData icon) = switch (type) {
      NoticeType.info => (c.info, c.infoSoft, c.infoBorder, Icons.info_outline),
      NoticeType.warning => (
        c.warning,
        c.warningSoft,
        c.warningBorder,
        Icons.warning_amber_rounded,
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(color: border),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          children: [
            Icon(icon, size: AppSizes.icon, color: fg),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: c.ink),
              ),
            ),
            if (action != null) ...[
              const SizedBox(width: AppSpacing.sm),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
