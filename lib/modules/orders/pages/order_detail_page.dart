import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_rule_exception.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/orders_controller.dart';
import 'package:field_orders/modules/orders/pages/order_conflict_page.dart';
import 'package:field_orders/modules/orders/pages/order_form_page.dart';
import 'package:field_orders/modules/orders/widgets/order_status_pill.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/currency_utils.dart';
import 'package:field_orders/shared/utils/formatters.dart';
import 'package:field_orders/shared/widgets/list_state_views.dart';
import 'package:field_orders/shared/widgets/info_row.dart';
import 'package:field_orders/shared/widgets/notice_banner.dart';
import 'package:field_orders/shared/widgets/section_box.dart';
import 'package:field_orders/shared/widgets/sync_status_chip.dart';

/// Detalhe do pedido com itens. Lê do SQLite; online, atualiza antes com
/// `GET /orders/{uuid}` (a lista não traz itens). Daqui saem editar, a
/// única ação de status permitida ao usuário e resolver conflito.
class OrderDetailPage extends ConsumerStatefulWidget {
  const OrderDetailPage({required this.localId, super.key});

  final int localId;

  @override
  ConsumerState<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends ConsumerState<OrderDetailPage> {
  Order? _order;
  bool _isLoading = true;
  String? _loadError;

  /// Aviso quando a atualização online falhou e a tela mostra o cache.
  String? _cacheNotice;

  /// Trava o Excluir enquanto a exclusão grava.
  bool _isDeleting = false;

  /// Trava a ação de status enquanto grava.
  bool _isChangingStatus = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  /// Lê o pedido pelo controller; falha online mantém o cache na tela.
  /// Com pedido na tela, recarrega sem trocar pelo loading.
  Future<void> _load() async {
    setState(() {
      _isLoading = _order == null;
      _loadError = null;
      _cacheNotice = null;
    });
    try {
      final detail = await ref
          .read(ordersControllerProvider.notifier)
          .loadOrder(widget.localId);
      if (!mounted) return;
      setState(() {
        _order = detail.order;
        _cacheNotice = detail.notice;
        _loadError = detail.order == null ? 'Pedido não encontrado.' : null;
        _isLoading = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _loadError = 'Não foi possível abrir o pedido.';
        _isLoading = false;
      });
    }
  }

  /// Edita o rascunho; se salvou, relê o pedido do cache.
  Future<void> _edit(Order order) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => OrderFormPage(order: order)),
    );
    if (saved ?? false) await _load();
  }

  /// Pedido novo com o mesmo cliente e itens; salvo, volta para a lista.
  Future<void> _repeat(Order order) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => OrderFormPage(repeat: order)),
    );
    if ((saved ?? false) && mounted) Navigator.of(context).pop();
  }

  /// Abre a resolução e relê o pedido na volta (resolvido ou não). Pedido
  /// descartado não existe mais: volta para a lista.
  Future<void> _resolveConflict(Order order) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => OrderConflictPage(
          order: order,
          isDeletion: order.isPendingDeletion,
        ),
      ),
    );
    final remaining = await ref
        .read(ordersControllerProvider.notifier)
        .findOrder(order.localId!);
    if (!mounted) return;
    if (remaining == null) {
      Navigator.of(context).pop();
      return;
    }
    await _load();
  }

  /// Confirma e leva o pedido a [target]; grava local e entra na fila.
  /// Regra violada (repositório) vira SnackBar.
  Future<void> _changeStatus(Order order, OrderStatus target) async {
    final isSend = target == OrderStatus.sent;
    final isConfirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isSend ? 'Enviar pedido?' : 'Faturar pedido?'),
        content: Text(
          isSend
              ? 'Depois de enviado, o pedido não pode mais ser editado. Sem '
                    'conexão, o envio fica na fila.'
              : 'O pedido será marcado como faturado. Sem conexão, a mudança '
                    'fica na fila.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(isSend ? 'Enviar' : 'Faturar'),
          ),
        ],
      ),
    );
    if (!(isConfirmed ?? false) || !mounted) return;
    setState(() => _isChangingStatus = true);
    try {
      await ref
          .read(ordersControllerProvider.notifier)
          .changeStatus(order.localId!, target);
      await _load();
    } on OrderRuleException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _isChangingStatus = false);
    }
  }

  /// Confirma e exclui o rascunho (offline entra na fila). Sucesso volta
  /// para a lista, que recarrega na volta.
  Future<void> _delete(Order order) async {
    final isConfirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir pedido?'),
        content: const Text(
          'O rascunho será excluído. Sem conexão, a exclusão fica na fila e '
          'é enviada quando a conexão voltar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: context.appColors.danger,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (!(isConfirmed ?? false) || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isDeleting = true);
    try {
      await ref.read(ordersControllerProvider.notifier).deleteOrder(order);
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('Pedido excluído.')));
      Navigator.of(context).pop();
    } on OrderRuleException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } on Exception {
      messenger.showSnackBar(
        const SnackBar(content: Text('Não foi possível excluir o pedido.')),
      );
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Fim do envio (como na lista): relê o pedido para o chip e o status.
    ref.listen(syncControllerProvider.select((sync) => sync.isSyncing), (
      wasSyncing,
      isSyncing,
    ) {
      if ((wasSyncing ?? false) && !isSyncing) unawaited(_load());
    });
    final order = _order;
    final user = ref.watch(sessionControllerProvider).user;
    // Edição precisa dos itens: sem eles (nunca baixados, offline), salvar
    // gravaria o pedido vazio.
    final canEdit = order != null && order.canEdit && order.items.isNotEmpty;
    final isConflict = order?.syncStatus == SyncStatus.conflict;
    // Erro: a ação principal é corrigir (editar reenvia).
    final canFix = (order?.isRejected ?? false) && canEdit;
    // Regra da API: rascunho → Enviar (dono/admin); enviado → Faturar (admin).
    final target = order == null || user == null || isConflict || canFix
        ? null
        : order.allowedStatusTargets(user).firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pedido'),
        actions: [
          // Precisa dos itens, como a edição.
          if (order != null && order.items.isNotEmpty)
            IconButton(
              tooltip: 'Repetir pedido',
              onPressed: () => unawaited(_repeat(order)),
              icon: const Icon(Icons.replay),
            ),
          if (canEdit)
            IconButton(
              tooltip: 'Editar pedido',
              onPressed: () => unawaited(_edit(order)),
              icon: const Icon(Icons.edit_outlined),
            ),
          // Só rascunho sem conflito de versão; offline também.
          if (order != null && order.canEdit)
            IconButton(
              tooltip: 'Excluir pedido',
              color: context.appColors.danger,
              onPressed: _isDeleting ? null : () => unawaited(_delete(order)),
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: _isLoading
          ? const LoadingStateView()
          : order == null
          ? ErrorStateView(message: _loadError, onRetry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: _OrderDetailBody(
                order: order,
                showSeller: user?.isAdmin ?? false,
                notice: _cacheNotice,
              ),
            ),
      // Barra só com a ação permitida; sem ação, sem barra.
      bottomNavigationBar:
          order == null || (!isConflict && !canFix && target == null)
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: isConflict
                    ? FilledButton.icon(
                        onPressed: () => unawaited(_resolveConflict(order)),
                        icon: const Icon(Icons.sync_problem),
                        label: const Text('Resolver conflito'),
                      )
                    : canFix
                    ? FilledButton.icon(
                        onPressed: () => unawaited(_edit(order)),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Corrigir'),
                      )
                    : FilledButton.icon(
                        onPressed: _isChangingStatus
                            ? null
                            : () => unawaited(_changeStatus(order, target!)),
                        icon: Icon(
                          target == OrderStatus.sent
                              ? Icons.send_outlined
                              : Icons.receipt_long_outlined,
                        ),
                        label: Text(
                          target == OrderStatus.sent
                              ? 'Enviar pedido'
                              : 'Faturar pedido',
                        ),
                      ),
              ),
            ),
    );
  }
}

/// Conteúdo do detalhe em seções com borda: topo com total e andamento,
/// Cliente, Itens e Informações.
class _OrderDetailBody extends StatelessWidget {
  const _OrderDetailBody({
    required this.order,
    required this.showSeller,
    this.notice,
  });

  final Order order;

  /// Admin vê o vendedor, como na lista.
  final bool showSeller;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: colors.inkMuted);
    final small = text.bodySmall?.copyWith(color: colors.inkMuted);
    const tabular = [FontFeature.tabularFigures()];
    final serverUuid = order.serverUuid;
    final sellerName = order.sellerName;
    final notes = order.notes ?? '';
    final wasEdited = !order.updatedAt.isAtSameMomentAs(order.createdAt);
    final itemCount = order.items.length;
    final infoRows = [
      if (showSeller && sellerName != null)
        InfoRow(label: 'Vendedor', value: sellerName),
      if (notes.isNotEmpty) InfoRow(label: 'Observações', value: notes),
    ];

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        if (notice != null) ...[
          NoticeBanner(type: NoticeType.warning, message: notice!),
          const SizedBox(height: AppSpacing.lg),
        ],
        // Motivo do conflito ou do erro enquanto não é resolvido.
        if (order.syncStatus != SyncStatus.synced &&
            order.conflictReason != null) ...[
          NoticeBanner(
            type: NoticeType.warning,
            message: order.conflictReason!,
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        // Topo: código, status, total em destaque e andamento.
        SectionBox(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (serverUuid == null)
                    Text(
                      'Novo, criado offline',
                      style: text.labelMedium?.copyWith(color: colors.info),
                    )
                  else
                    Text(
                      Formatters.shortCode(serverUuid),
                      style: AppTheme.code(colors.inkMuted),
                    ),
                  OrderStatusPill(order: order),
                  // R7: situação do envio, sempre visível.
                  SyncStatusChip(status: order.syncStatus, showLabel: true),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                CurrencyUtils.format(order.total),
                style: text.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: tabular,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Criado em ${Formatters.dateTime(order.createdAt)}',
                style: small,
              ),
              if (wasEdited)
                Text(
                  'Editado em ${Formatters.dateTime(order.updatedAt)}',
                  style: small,
                ),
              const SizedBox(height: AppSpacing.lg),
              _StatusTimeline(order: order),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionBox(
          title: 'Cliente',
          child: Row(
            children: [
              Icon(Icons.storefront_outlined, color: colors.brandText),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(order.customerName, style: text.titleSmall),
                    if (order.customerDocument != null)
                      Text(
                        Formatters.cnpj(order.customerDocument!),
                        style: AppTheme.code(colors.inkMuted),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionBox.rows(
          title: 'Itens',
          rows: [
            if (order.items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Text(
                  'Itens disponíveis quando houver conexão.',
                  style: muted,
                ),
              ),
            // Nome e "3 × R$ 24,00" à esquerda, subtotal à direita.
            for (final item in order.items)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.productName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodyLarge,
                          ),
                          Text(
                            '${item.quantity} × '
                            '${CurrencyUtils.format(item.unitPrice)}',
                            style: muted?.copyWith(fontFeatures: tabular),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      CurrencyUtils.format(item.subtotalInCents / 100),
                      style: text.bodyLarge?.copyWith(fontFeatures: tabular),
                    ),
                  ],
                ),
              ),
            // Rodapé: quantidade de itens e total.
            Container(
              color: colors.surfaceSunken,
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      itemCount == 1 ? '1 item' : '$itemCount itens',
                      style: muted,
                    ),
                  ),
                  Text('Total', style: muted),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    CurrencyUtils.format(order.total),
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: tabular,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (infoRows.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          SectionBox.rows(title: 'Informações', rows: infoRows),
        ],
      ],
    );
  }
}

/// Andamento Rascunho → Enviado → Faturado: etapa atual e anteriores na cor
/// do status, seguintes apagadas.
class _StatusTimeline extends StatelessWidget {
  const _StatusTimeline({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final (active, _) = OrderStatusPill.colorsOf(order, colors);
    final current = order.status.index;

    return Semantics(
      label: 'Etapa atual: ${order.status.label}',
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final step in OrderStatus.values) ...[
              if (step.index > 0)
                Expanded(
                  child: Padding(
                    // Traço na altura do meio do ícone.
                    padding: const EdgeInsets.only(
                      top:
                          (AppSizes.iconSmall - AppSizes.progressStrokeSmall) /
                          2,
                      left: AppSpacing.xs,
                      right: AppSpacing.xs,
                    ),
                    child: Container(
                      height: AppSizes.progressStrokeSmall,
                      color: step.index <= current
                          ? active
                          : colors.borderStrong,
                    ),
                  ),
                ),
              Column(
                children: [
                  Icon(
                    step.index < current
                        ? Icons.check_circle
                        : step.index == current
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: AppSizes.iconSmall,
                    color: step.index <= current ? active : colors.borderStrong,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    step.label,
                    maxLines: 1,
                    style: text.labelSmall?.copyWith(
                      color: step.index == current
                          ? colors.ink
                          : colors.inkMuted,
                      fontWeight: step.index == current
                          ? FontWeight.w700
                          : null,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
