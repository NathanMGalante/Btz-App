import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/orders/models/order_item.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/currency_utils.dart';
import 'package:field_orders/shared/utils/validators.dart';
import 'package:field_orders/shared/widgets/metric_block.dart';

/// Linha de item no formulário do pedido (componente QuantityStepper do DS):
/// produto, stepper de quantidade, remover e bloco quantidade · valor
/// unitário · total.
/// A quantidade também pode ser digitada, entre 1 e 9999 (limite da API).
class OrderItemTile extends StatefulWidget {
  const OrderItemTile({
    required this.item,
    required this.onQuantityChanged,
    required this.onRemove,
    this.previousUnitPrice,
    this.isUnavailable = false,
    super.key,
  });

  /// Menor quantidade pelo stepper; para tirar o item use "Remover".
  static const minQuantity = Validators.quantityMin;
  static const maxQuantity = Validators.quantityMax;

  final OrderItem item;
  final ValueChanged<int> onQuantityChanged;
  final VoidCallback onRemove;

  /// Preço gravado no pedido quando o atual é outro (edição): sai riscado.
  final num? previousUnitPrice;

  /// Produto fora do cache ou inativo: o servidor vai recusar o pedido.
  final bool isUnavailable;

  @override
  State<OrderItemTile> createState() => _OrderItemTileState();
}

class _OrderItemTileState extends State<OrderItemTile> {
  late final _quantity = TextEditingController(text: '${widget.item.quantity}');
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    // Saiu do campo com valor inválido (vazio ou 0): normaliza para o mínimo.
    _focus.addListener(() {
      if (!_focus.hasFocus) _normalize();
    });
  }

  @override
  void didUpdateWidget(OrderItemTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Stepper mudou a quantidade: o campo acompanha.
    if (int.tryParse(_quantity.text) != widget.item.quantity) _syncText();
  }

  @override
  void dispose() {
    _quantity.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _syncText() => _quantity.text = '${widget.item.quantity}';

  void _normalize() {
    final quantity = int.tryParse(_quantity.text);
    if (quantity == null || quantity < OrderItemTile.minQuantity) {
      _quantity.text = '${OrderItemTile.minQuantity}';
      widget.onQuantityChanged(OrderItemTile.minQuantity);
    } else {
      _syncText();
    }
  }

  void _onTyped(String text) {
    final quantity = int.tryParse(text);
    if (quantity != null && quantity >= OrderItemTile.minQuantity) {
      widget.onQuantityChanged(quantity);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final subtotal = CurrencyUtils.format(item.subtotalInCents / 100);
    final unitPrice = CurrencyUtils.format(item.unitPrice);
    final previousUnitPrice = widget.previousUnitPrice;
    final muted = text.bodyMedium?.copyWith(color: colors.inkMuted);
    final quantityStyle = text.titleMedium?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    // Fora de listagem: só borda, sem card.
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.productName,
                    style: text.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: 'Remover item',
                  onPressed: widget.onRemove,
                  icon: Icon(Icons.delete_outline, color: colors.danger),
                ),
              ],
            ),
            // Preço unitário já está na conta; aqui só a troca de preço.
            if (previousUnitPrice != null)
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: CurrencyUtils.format(previousUnitPrice),
                      style: const TextStyle(
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                    TextSpan(text: ' $unitPrice'),
                    TextSpan(
                      text: ' · preço atualizado',
                      style: TextStyle(color: colors.info),
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            if (widget.isUnavailable)
              Text(
                'Produto indisponível: o servidor pode recusar o pedido.',
                style: text.bodySmall?.copyWith(color: colors.caution),
              ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                // Stepper em pílula com contorno border-strong.
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: colors.borderStrong),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Diminuir',
                        onPressed: item.quantity > OrderItemTile.minQuantity
                            ? () => widget.onQuantityChanged(item.quantity - 1)
                            : null,
                        icon: const Icon(Icons.remove),
                      ),
                      SizedBox(
                        width: AppSizes.quantityFieldWidth,
                        child: Semantics(
                          label: 'Quantidade',
                          child: TextField(
                            controller: _quantity,
                            focusNode: _focus,
                            style: quantityStyle,
                            textAlign: TextAlign.center,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            // Só dígitos e no máximo 4: nunca passa de 9999.
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(
                                '${OrderItemTile.maxQuantity}'.length,
                              ),
                            ],
                            onChanged: _onTyped,
                            // No celular o toque fora não tira o foco sozinho.
                            onTapOutside: (_) => _focus.unfocus(),
                            // Campo sem moldura: o contorno é o da pílula.
                            decoration: const InputDecoration(
                              isCollapsed: true,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              constraints: BoxConstraints(),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Aumentar',
                        onPressed: item.quantity < OrderItemTile.maxQuantity
                            ? () => widget.onQuantityChanged(item.quantity + 1)
                            : null,
                        icon: Icon(Icons.add, color: colors.brandText),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            MetricBlock([
              (
                label: 'Quantidade',
                value: '${item.quantity}',
                valueStyle: null,
              ),
              (label: 'Valor unitário', value: unitPrice, valueStyle: null),
              (label: 'Total', value: subtotal, valueStyle: null),
            ]),
          ],
        ),
      ),
    );
  }
}
