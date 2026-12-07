import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/customers/widgets/customer_card.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/order_form_controller.dart';
import 'package:field_orders/modules/orders/order_form_state.dart';
import 'package:field_orders/modules/orders/widgets/customer_selector.dart';
import 'package:field_orders/modules/orders/widgets/order_item_tile.dart';
import 'package:field_orders/modules/orders/widgets/picker_sheet.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/widgets/product_card.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/currency_utils.dart';
import 'package:field_orders/shared/utils/formatters.dart';
import 'package:field_orders/shared/utils/validators.dart';

/// Criar ou editar pedido (só rascunho). Funciona offline: salva no SQLite
/// (rascunho ou já enviado), entra na fila de sync e volta para a lista com
/// `true`. Voltar com alteração não salva pede confirmação.
class OrderFormPage extends ConsumerStatefulWidget {
  const OrderFormPage({super.key, this.order, this.customer, this.repeat});

  /// Nulo = novo pedido. Na edição, vem com os itens carregados.
  final Order? order;

  /// Cliente já escolhido no pedido novo (vindo da aba Pedidos); ainda
  /// pode ser trocado.
  final Customer? customer;

  /// Pedido novo copiando cliente e itens deste (ação "Repetir").
  final Order? repeat;

  @override
  ConsumerState<OrderFormPage> createState() => _OrderFormPageState();
}

/// Escolha no alerta de saída com alteração não salva.
enum _ExitChoice { leave, saveDraft, stay }

class _OrderFormPageState extends ConsumerState<OrderFormPage> {
  late final _notes = TextEditingController(text: widget.order?.notes);

  /// Botão que disparou o salvamento em andamento (rótulo do loading).
  bool _isSending = false;
  bool _isExitDialogOpen = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  OrderFormArgs get _args =>
      (order: widget.order, customer: widget.customer, repeat: widget.repeat);

  OrderFormController get _controller =>
      ref.read(orderFormControllerProvider(_args).notifier);

  Future<void> _pickCustomer() async {
    final customer = await showPickerSheet(
      context,
      PickerSheet<Customer>(
        title: 'Escolher cliente',
        hint: 'Buscar por razão social',
        fetchPage: _controller.fetchCustomers,
        itemBuilder: (context, customer, onTap) =>
            CustomerCard(customer: customer, onTap: onTap),
      ),
    );
    if (customer != null) _controller.selectCustomer(customer);
  }

  Future<void> _addProduct() async {
    final product = await showPickerSheet(
      context,
      PickerSheet<Product>(
        title: 'Adicionar produto',
        hint: 'Buscar por nome ou SKU',
        fetchPage: _controller.fetchProducts,
        itemBuilder: (context, product, onTap) =>
            ProductCard(product: product, onTap: onTap),
      ),
    );
    if (product != null) _controller.addProduct(product);
  }

  /// [shouldSend] = "Enviar"; senão "Salvar como rascunho". Salvou: volta para a
  /// lista com `true`.
  Future<void> _save({required bool shouldSend}) async {
    setState(() => _isSending = shouldSend);
    final wasSaved = await _controller.save(
      _notes.text,
      shouldSend: shouldSend,
    );
    if (wasSaved && mounted) Navigator.of(context).pop(true);
  }

  /// Itens ou observação diferentes do pedido original (vazio no novo); na
  /// edição, troca de cliente também conta. Só cliente no pedido novo não.
  bool _hasChanges(OrderFormState form) {
    final original = widget.order;
    final customer = form.customer;
    return _notes.text.trim() != (original?.notes ?? '') ||
        !Order.hasSameItems(form.items, original?.items ?? const []) ||
        (original != null &&
            customer != null &&
            customer.uuid != original.customerUuid);
  }

  /// Voltar (botão ou gesto): sem alteração sai; com alteração pergunta e,
  /// havendo produto, oferece salvar como rascunho. A flag evita empilhar
  /// diálogos.
  Future<void> _confirmExit() async {
    final form = ref.read(orderFormControllerProvider(_args));
    if (form.isSaving || _isExitDialogOpen) return;
    final navigator = Navigator.of(context);
    if (!_hasChanges(form)) {
      navigator.pop();
      return;
    }
    final hasItems = form.items.isNotEmpty;
    _isExitDialogOpen = true;
    final choice = await showDialog<_ExitChoice>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Há dados não salvos'),
        content: Text(
          hasItems
              ? 'Deseja salvar o pedido como rascunho antes de sair?'
              : 'Se sair agora, as alterações serão perdidas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(_ExitChoice.leave),
            child: Text(hasItems ? 'Sair sem salvar' : 'Sair'),
          ),
          if (hasItems)
            TextButton(
              onPressed: () => Navigator.of(context).pop(_ExitChoice.saveDraft),
              child: const Text('Salvar como rascunho e sair'),
            ),
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(_ExitChoice.stay),
            child: const Text('Permanecer'),
          ),
        ],
      ),
    );
    _isExitDialogOpen = false;
    if (!mounted) return;
    switch (choice) {
      case _ExitChoice.leave:
        navigator.pop();
      case _ExitChoice.saveDraft:
        // Falha de validação (ex.: sem cliente) fica na tela com o erro.
        await _save(shouldSend: false);
      case _ExitChoice.stay || null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final form = ref.watch(orderFormControllerProvider(_args));
    final controller = _controller;
    final items = form.items;
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final total = CurrencyUtils.format(controller.total);
    final serverUuid = widget.order?.serverUuid;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.order == null ? 'Novo pedido' : 'Editar pedido'),
          actions: [
            if (serverUuid != null)
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.lg),
                child: Center(
                  child: Text(
                    Formatters.shortCode(serverUuid),
                    style: AppTheme.code(colors.inkMuted),
                  ),
                ),
              ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            Text('Cliente', style: text.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            CustomerSelector(
              name: controller.customerName,
              document:
                  form.customer?.document ?? widget.order?.customerDocument,
              onTap: _pickCustomer,
            ),
            const SizedBox(height: AppSpacing.xxl),
            Row(
              children: [
                Expanded(child: Text('Itens', style: text.titleMedium)),
                TextButton.icon(
                  onPressed: _addProduct,
                  icon: const Icon(Icons.add),
                  label: const Text('Adicionar produto'),
                ),
              ],
            ),
            if (form.skippedProducts > 0)
              Text(
                'Produtos indisponíveis ficaram de fora: '
                '${form.skippedProducts}.',
                style: text.bodySmall?.copyWith(color: colors.caution),
              ),
            if (items.isEmpty)
              Text(
                'Nenhum item ainda.',
                style: text.bodyMedium?.copyWith(color: colors.inkMuted),
              ),
            for (var i = 0; i < items.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: OrderItemTile(
                  key: ValueKey(items[i].productUuid),
                  item: items[i],
                  previousUnitPrice: form.previousPrices[items[i].productUuid],
                  isUnavailable: form.unavailableProducts.contains(
                    items[i].productUuid,
                  ),
                  onQuantityChanged: (quantity) =>
                      controller.changeQuantity(i, quantity),
                  onRemove: () => controller.removeItem(i),
                ),
              ),
            const SizedBox(height: AppSpacing.lg),
            // Contador mostra o limite da API.
            TextField(
              controller: _notes,
              maxLines: null,
              maxLength: Validators.notesMaxLength,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Observação'),
            ),
            if (form.error != null) ...[
              const SizedBox(height: AppSpacing.lg),
              Text(form.error!, style: TextStyle(color: colors.danger)),
            ],
          ],
        ),
        // Barra fixa no rodapé: total recalculado na hora + rascunho/enviar.
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Total',
                        style: text.labelMedium?.copyWith(
                          color: colors.inkMuted,
                        ),
                      ),
                    ),
                    Text(
                      total,
                      style: text.titleLarge?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                // O tema dá largura mínima infinita; dentro da Row isso lança
                // erro de layout e a tela fica em branco.
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, AppSizes.controlHeight),
                        ),
                        onPressed: form.isSaving
                            ? null
                            : () => _save(shouldSend: false),
                        child: Text(
                          form.isSaving && !_isSending
                              ? 'Salvando…'
                              : 'Salvar como rascunho',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, AppSizes.controlHeight),
                        ),
                        onPressed: form.isSaving
                            ? null
                            : () => _save(shouldSend: true),
                        child: Text(
                          form.isSaving && _isSending ? 'Enviando…' : 'Enviar',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
