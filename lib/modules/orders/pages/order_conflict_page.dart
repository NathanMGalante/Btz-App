import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/orders_controller.dart';
import 'package:field_orders/modules/orders/pages/order_form_page.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/currency_utils.dart';
import 'package:field_orders/shared/utils/formatters.dart';
import 'package:field_orders/shared/widgets/notice_banner.dart';
import 'package:field_orders/shared/widgets/version_compare.dart';

/// Resolução de conflito de versão (R8, E35): compara a versão do aparelho
/// com a do servidor e oferece manter, usar a do servidor ou editar e
/// reenviar. [order] vem de `findOrder`, com `serverSnapshot`. Pedido
/// recusado ("Erro") não passa por aqui: corrige-se pelo detalhe.
class OrderConflictPage extends ConsumerStatefulWidget {
  const OrderConflictPage({
    required this.order,
    this.isDeletion = false,
    super.key,
  });

  final Order order;

  /// Conflito de versão (E35) com DELETE na fila: "Manter a minha" exclui
  /// mesmo assim e "Usar a do servidor" mantém o pedido.
  final bool isDeletion;

  @override
  ConsumerState<OrderConflictPage> createState() => _OrderConflictPageState();
}

class _OrderConflictPageState extends ConsumerState<OrderConflictPage> {
  bool _isSaving = false;

  /// [shouldKeepMine] = "Manter a minha" (reenvia com a versão do servidor);
  /// senão "Usar a do servidor" (descarta a alteração local).
  Future<void> _resolve({required bool shouldKeepMine}) async {
    setState(() => _isSaving = true);
    try {
      await ref
          .read(ordersControllerProvider.notifier)
          .resolveConflict(widget.order, shouldKeepMine: shouldKeepMine);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  /// Abre o formulário com a minha versão; salvar reenvia com a versão do
  /// servidor (`ordersRepository.update`) e fecha o conflito.
  Future<void> _editAndResend() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => OrderFormPage(order: widget.order)),
    );
    if ((saved ?? false) && mounted) Navigator.of(context).pop(true);
  }

  static String _items(Order order) => order.items.isEmpty
      ? '—'
      : [
          for (final item in order.items)
            '${item.quantity} × ${item.productName}',
        ].join('\n');

  static String _notes(Order order) =>
      (order.notes ?? '').isEmpty ? '—' : order.notes!;

  @override
  Widget build(BuildContext context) {
    final mine = widget.order;
    // Conflito sempre traz o snapshot (`SyncStatus.fromColumns`).
    final server = mine.serverSnapshot!;
    final reason = mine.conflictReason;
    // Edição precisa dos itens e de rascunho no servidor (`canEdit`).
    final canEdit = !widget.isDeletion && mine.canEdit && mine.items.isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Conflito no pedido')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          if (reason != null) ...[
            NoticeBanner(type: NoticeType.warning, message: reason),
            const SizedBox(height: AppSpacing.lg),
          ],
          Text(
            widget.isDeletion
                ? 'Você excluiu este pedido, mas ele foi alterado no servidor '
                      'depois. Exclua mesmo assim ou mantenha o pedido com a '
                      'versão do servidor.'
                : 'Este pedido foi alterado no servidor depois da sua edição. '
                      'Escolha qual versão fica ou edite a sua e reenvie.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          VersionCompare(
            mineSubtitle: 'Editada ${Formatters.relativeDate(mine.updatedAt)}',
            serverSubtitle: [
              if (server.sellerName != null) server.sellerName!,
              Formatters.relativeDate(server.updatedAt),
            ].join(' · '),
            fields: [
              (
                label: 'Status',
                mine: mine.status.label,
                server: server.status.label,
              ),
              (
                label: 'Cliente',
                mine: mine.customerName,
                server: server.customerName,
              ),
              (label: 'Itens', mine: _items(mine), server: _items(server)),
              (label: 'Observação', mine: _notes(mine), server: _notes(server)),
              (
                label: 'Total',
                mine: CurrencyUtils.format(mine.total),
                server: CurrencyUtils.format(server.total),
              ),
            ],
          ),
          if (canEdit) ...[
            const SizedBox(height: AppSpacing.lg),
            OutlinedButton.icon(
              onPressed: _isSaving ? null : () => unawaited(_editAndResend()),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Editar e reenviar'),
            ),
          ],
        ],
      ),
      // Ações fixas no rodapé, como no componente VersionCompare.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: VersionCompareActions(
            secondary: OutlinedButton(
              onPressed: _isSaving
                  ? null
                  : () => unawaited(_resolve(shouldKeepMine: false)),
              child: Text(
                widget.isDeletion ? 'Manter o pedido' : 'Usar a do servidor',
              ),
            ),
            primary: FilledButton(
              onPressed: _isSaving
                  ? null
                  : () => unawaited(_resolve(shouldKeepMine: true)),
              child: Text(
                widget.isDeletion ? 'Excluir mesmo assim' : 'Manter a minha',
              ),
            ),
          ),
        ),
      ),
    );
  }
}
