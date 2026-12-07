import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';

/// Faixa acima da lista de pedidos: quantas alterações (pedidos, clientes,
/// produtos) aguardam envio e o botão
/// "Sincronizar agora". Itens em Erro/Conflito aparecem à parte: o envio os
/// pula, então só com eles a faixa vira aviso sem botão. Some quando não há
/// nada pendente, nada a resolver nem erro.
/// Offline o botão fica desabilitado e o motivo aparece no texto.
class SyncPendingBar extends ConsumerWidget {
  const SyncPendingBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncControllerProvider);
    // Nada a mostrar: não ocupa espaço na lista.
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
    // Nada para enviar, só itens a resolver: aviso sem "Sincronizar agora".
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
      // Conta pedidos, clientes e produtos: texto neutro.
      0 => 'Nenhuma alteração aguardando envio',
      1 => '1 alteração aguardando envio',
      _ => '$count alterações aguardando envio',
    };
    // Prioridade do texto de apoio: enviando > sem conexão > último erro >
    // horário do último envio.
    final detail = sync.isSyncing
        ? 'Enviando…'
        : !sync.isOnline
        ? 'Sem conexão. O envio começa quando a internet voltar.'
        : sync.lastError ?? sync.lastSyncedLabel;

    return _Bar(
      icon: Icons.cloud_upload_outlined,
      iconColor: colors.warning,
      background: colors.warningSoft,
      border: colors.warningBorder,
      summary: summary,
      detail: detail,
      attention: attention > 0 ? attentionLabel : null,
      // Só habilita online e fora de um envio em andamento.
      action: TextButton(
        onPressed: sync.isOnline && !sync.isSyncing
            ? () =>
                  unawaited(ref.read(syncControllerProvider.notifier).syncNow())
            : null,
        child: const Text('Sincronizar agora'),
      ),
    );
  }
}

/// Moldura da faixa: ícone, resumo, apoio, linha de atenção e ação opcional.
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
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: background,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          Icon(icon, color: iconColor),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  summary,
                  style: text.labelLarge?.copyWith(color: colors.ink),
                ),
                if (detail != null)
                  Text(
                    detail!,
                    style: text.bodySmall?.copyWith(color: colors.inkMuted),
                  ),
                if (attention != null)
                  Text(
                    attention!,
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
