import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';

class SyncPendingBar extends ConsumerWidget {
  const SyncPendingBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncControllerProvider);
    if (sync.pendingCount == 0 &&
        sync.attentionCount == 0 &&
        sync.lastError == null &&
        !sync.isSyncing) {
      return const SizedBox.shrink();
    }

    final colors = context.appColors;
    final count = sync.pendingCount;
    final attention = sync.attentionCount;
    final attentionLabel = attention == 1
        ? '1 item com erro ou conflito'
        : '$attention itens com erro ou conflito';
    if (count == 0 && attention > 0 && !sync.isSyncing) {
      return _Bar(
        icon: Icons.sync_problem,
        iconColor: colors.danger,
        background: colors.dangerSoft,
        border: colors.dangerBorder,
        summary: '$attentionLabel — toque no item para resolver',
        detail: sync.lastError,
      );
    }
    final summary = switch (count) {
      0 => 'Nenhuma alteração aguardando envio',
      1 => '1 alteração aguardando envio',
      _ => '$count alterações aguardando envio',
    };

    return _Bar(
      icon: Icons.cloud_upload_outlined,
      iconColor: colors.warning,
      background: colors.warningSoft,
      border: colors.warningBorder,
      summary: summary,
      detail: sync.lastError,
      attention: attention > 0 ? attentionLabel : null,
      action: sync.isSyncing
          ? SizedBox.square(
              dimension: AppSizes.iconSmall,
              child: CircularProgressIndicator(
                strokeWidth: AppSizes.progressStrokeSmall,
                color: colors.warning,
                semanticsLabel: 'Enviando',
              ),
            )
          : sync.isOnline
          ? TextButton(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: () => unawaited(
                ref.read(syncControllerProvider.notifier).syncNow(),
              ),
              child: const Text('Sincronizar agora'),
            )
          : null,
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.icon,
    required this.iconColor,
    required this.background,
    required this.border,
    required this.summary,
    this.detail,
    this.attention,
    this.action,
  });

  final IconData icon;
  final Color iconColor;
  final Color background;
  final Color border;
  final String summary;
  final String? detail;
  final String? attention;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: background,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          Icon(icon, size: AppSizes.iconSmall, color: iconColor),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelMedium?.copyWith(color: colors.ink),
                ),
                if (detail != null)
                  Text(
                    detail!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(color: colors.inkMuted),
                  ),
                if (attention != null)
                  Text(
                    attention!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(color: colors.danger),
                  ),
              ],
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}
