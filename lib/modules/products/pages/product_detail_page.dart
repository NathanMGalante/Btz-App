import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/pages/product_form_page.dart';
import 'package:field_orders/modules/products/products_controller.dart';
import 'package:field_orders/modules/products/products_repository.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/currency_utils.dart';
import 'package:field_orders/shared/utils/formatters.dart';
import 'package:field_orders/shared/widgets/info_row.dart';
import 'package:field_orders/shared/widgets/notice_banner.dart';
import 'package:field_orders/shared/widgets/section_box.dart';
import 'package:field_orders/shared/widgets/sync_status_chip.dart';
import 'package:field_orders/shared/widgets/version_compare.dart';

class ProductDetailPage extends ConsumerStatefulWidget {
  const ProductDetailPage({required this.product, this.onSaved, super.key});

  final Product product;

  final VoidCallback? onSaved;

  @override
  ConsumerState<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends ConsumerState<ProductDetailPage> {
  late Product _product = widget.product;

  bool _isDeleting = false;

  bool _isTogglingActive = false;

  Future<void> _edit() async {
    final updated = await Navigator.of(context).push<Product>(
      MaterialPageRoute(builder: (_) => ProductFormPage(product: _product)),
    );
    if (updated == null || !mounted) return;
    await _reload(updated);
    if (!mounted) return;
    widget.onSaved?.call();
  }

  Future<void> _reload(Product product) async {
    final found = await ref
        .read(productsRepositoryProvider)
        .findByUuid(product.uuid, sku: product.sku);
    if (mounted) setState(() => _product = found ?? product);
  }

  bool _isUsingServer = false;

  Future<void> _useServer() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isUsingServer = true);
    try {
      await ref.read(productsRepositoryProvider).useServerVersion(_product);
      await _reload(_product);
      widget.onSaved?.call();
    } on Exception {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Não foi possível usar o produto do servidor.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isUsingServer = false);
    }
  }

  Future<void> _setActive(bool isActive) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isTogglingActive = true);
    try {
      final errors = await ref
          .read(productsControllerProvider.notifier)
          .setActive(_product, isActive);
      if (errors != null) {
        messenger.showSnackBar(
          SnackBar(content: Text(errors.values.join('\n'))),
        );
        return;
      }
      await _reload(_product.copyWith(isActive: isActive));
      widget.onSaved?.call();
    } on ApiException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _isTogglingActive = false);
    }
  }

  Future<void> _delete() async {
    final isConfirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir produto?'),
        content: const Text(
          'O produto sai do catálogo. Pedidos antigos mantêm o item.',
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
      await ref.read(productsControllerProvider.notifier).delete(_product);
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
    if (!mounted) return;
    messenger.showSnackBar(const SnackBar(content: Text('Produto excluído.')));
    widget.onSaved?.call();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncControllerProvider.select((sync) => sync.isSyncing), (
      wasSyncing,
      isSyncing,
    ) {
      if ((wasSyncing ?? false) && !isSyncing) unawaited(_reload(_product));
    });
    final product = _product;
    final unit = product.unit;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Produto'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: IconButton.filledTonal(
              tooltip: 'Editar produto',
              onPressed: () => unawaited(_edit()),
              icon: const Icon(Icons.edit_outlined),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: IconButton(
              tooltip: 'Excluir produto',
              color: context.appColors.danger,
              onPressed: !_isDeleting ? () => unawaited(_delete()) : null,
              icon: const Icon(Icons.delete_outline),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: SyncStatusChip(
              status: product.syncStatus,
              showLabel: true,
              isSyncing: ref.watch(
                syncControllerProvider.select((sync) => sync.isSyncing),
              ),
            ),
          ),
          if (product.syncStatus == SyncStatus.rejected) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Erro: ${product.conflictReason ?? ''}',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: context.appColors.danger),
            ),
            const SizedBox(height: AppSpacing.sm),
            FilledButton.icon(
              onPressed: () => unawaited(_edit()),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Corrigir'),
            ),
          ],
          if (product.serverSnapshot case final server?
              when product.syncStatus == SyncStatus.conflict) ...[
            const SizedBox(height: AppSpacing.md),
            if (product.conflictReason != null) ...[
              NoticeBanner(
                type: NoticeType.warning,
                message: product.conflictReason!,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            Text(
              'O servidor já tem o produto abaixo. Use o do servidor (os '
              'pedidos passam a usar o cadastro existente) ou edite o seu e '
              'reenvie.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            VersionCompare(
              mineSubtitle: 'Neste aparelho',
              fields: _compareFields(product, server),
            ),
            const SizedBox(height: AppSpacing.md),
            VersionCompareActions(
              secondary: OutlinedButton(
                onPressed: _isUsingServer
                    ? null
                    : () => unawaited(_useServer()),
                child: const Text('Usar o do servidor'),
              ),
              primary: FilledButton(
                onPressed: () => unawaited(_edit()),
                child: const Text('Editar e reenviar'),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          SectionBox.rows(
            title: 'Produto',
            rows: [
              InfoRow(label: 'Nome', value: product.name),
              InfoRow(
                label: 'SKU',
                value: product.sku,
                valueStyle: AppTheme.codeOf(
                  Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              InfoRow(
                label: 'Unidade',
                value: unit == null ? '' : '${unit.label} (${unit.code})',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionBox.rows(
            title: 'Venda',
            rows: [
              InfoRow(
                label: 'Preço',
                value: CurrencyUtils.format(product.price),
              ),
              SwitchListTile(
                title: const Text('Produto ativo'),
                value: product.isActive,
                onChanged: _isTogglingActive
                    ? null
                    : (value) => unawaited(_setActive(value)),
              ),
              InfoRow(
                label: 'Data de cadastro',
                value: Formatters.dateTime(product.createdAt),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

List<CompareField> _compareFields(Product mine, Product server) {
  String unit(Product product) => product.unit?.code ?? '—';
  String situation(Product product) => product.isActive ? 'Ativo' : 'Inativo';
  return [
    CompareField(label: 'Nome', mine: mine.name, server: server.name),
    CompareField(label: 'SKU', mine: mine.sku, server: server.sku),
    CompareField(label: 'Unidade', mine: unit(mine), server: unit(server)),
    CompareField(
      label: 'Preço',
      mine: CurrencyUtils.format(mine.price),
      server: CurrencyUtils.format(server.price),
    ),
    CompareField(
      label: 'Situação',
      mine: situation(mine),
      server: situation(server),
    ),
  ];
}
