import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/models/product_unit.dart';
import 'package:field_orders/modules/products/products_controller.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/currency_input_formatter.dart';
import 'package:field_orders/shared/utils/sku_input_formatter.dart';
import 'package:field_orders/shared/utils/sku_suggester.dart';
import 'package:field_orders/shared/utils/validators.dart';

/// Cadastro e edição de produto. Mesmo fluxo do cliente: salva no aparelho
/// e a recusa do servidor aparece no detalhe do produto.
class ProductFormPage extends ConsumerStatefulWidget {
  const ProductFormPage({super.key, this.product});

  /// Nulo = novo produto.
  final Product? product;

  @override
  ConsumerState<ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends ConsumerState<ProductFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final _sku = TextEditingController(text: widget.product?.sku);
  late final _name = TextEditingController(text: widget.product?.name);
  late ProductUnit? _unit = widget.product?.unit;
  String? _unitError;

  // Sugestão de SKU só no cadastro e até o usuário digitar no campo.
  late bool _wasSkuEdited = widget.product != null;

  // Preço editado no formato brasileiro (vírgula); a API usa ponto.
  late final _price = TextEditingController(
    text: CurrencyInputFormatter.fromValue(widget.product?.price),
  );
  late bool _isActive = widget.product?.isActive ?? true;

  bool _isSaving = false;

  // Recusa do servidor ao salvar: por campo da API (some ao editar o campo)
  // e geral para campo sem lugar na tela ou erro sem resposta de validação.
  Map<String, String> _serverErrors = {};
  String? _generalError;

  // Na ordem da tela, para focar o primeiro campo com erro.
  final _focusNodes = {
    for (final field in ['name', 'unit', 'sku', 'price']) field: FocusNode(),
  };

  @override
  void dispose() {
    _sku.dispose();
    _name.dispose();
    _price.dispose();
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _clearServerError(String field) {
    if (_serverErrors.containsKey(field)) {
      setState(() => _serverErrors.remove(field));
    }
  }

  void _showServerErrors(Map<String, String> errors) {
    setState(() {
      _serverErrors = {
        for (final MapEntry(:key, :value) in errors.entries)
          if (_focusNodes.containsKey(key)) key: value,
      };
      final unmapped = [
        for (final MapEntry(:key, :value) in errors.entries)
          if (!_focusNodes.containsKey(key)) value,
      ];
      _generalError = unmapped.isEmpty ? null : unmapped.join('\n');
    });
    _focusNodes.entries
        .where((entry) => _serverErrors.containsKey(entry.key))
        .firstOrNull
        ?.value
        .requestFocus();
  }

  /// Obrigatória; produto antigo com unidade fora do enum chega nulo e precisa escolher.
  String? _validateUnit() => _unit == null ? Validators.requiredMessage : null;

  /// Valida, salva no aparelho e volta com o produto; o sync envia depois.
  Future<void> _save() async {
    setState(() => _unitError = _validateUnit());
    if (!_formKey.currentState!.validate() || _unitError != null) return;

    // Novo produto: o repositório gera o uuid temporário; aqui só preenchem o modelo.
    final base =
        widget.product ??
        Product(
          uuid: '',
          sku: '',
          name: '',
          unit: null,
          price: 0,
          isActive: true,
          createdAt: DateTime.now(),
        );
    final product = base.copyWith(
      sku: _sku.text.trim(),
      name: _name.text.trim(),
      unit: _unit,
      price: CurrencyInputFormatter.toValue(_price.text),
      isActive: _isActive,
    );

    setState(() {
      _isSaving = true;
      _serverErrors = {};
      _generalError = null;
    });
    final Map<String, String>? errors;
    try {
      errors = await ref
          .read(productsControllerProvider.notifier)
          .save(product, isNew: widget.product == null);
    } on ApiException catch (error) {
      if (mounted) setState(() => _generalError = error.message);
      return;
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
    if (!mounted) return;
    // Recusado (ex.: SKU duplicado): continua no formulário com o erro.
    if (errors != null) {
      _showServerErrors(errors);
      return;
    }
    Navigator.of(context).pop(product);
  }

  @override
  Widget build(BuildContext context) {
    // Campo de texto padrão do formulário.
    Widget field(
      TextEditingController controller,
      String label, {
      required String apiField,
      FormFieldValidator<String>? validator,
      TextInputType? keyboardType,
      List<TextInputFormatter>? inputFormatters,
      ValueChanged<String>? onChanged,
      String? helperText,
      Widget? suffix,
      TextInputAction textInputAction = TextInputAction.next,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        focusNode: _focusNodes[apiField],
        inputFormatters: inputFormatters,
        onChanged: (value) {
          _clearServerError(apiField);
          onChanged?.call(value);
        },
        textInputAction: textInputAction,
        validator: validator,
        // Cada campo só valida após sua própria interação (ou ao salvar).
        autovalidateMode: AutovalidateMode.onUserInteraction,
        decoration: InputDecoration(
          labelText: label,
          errorText: _serverErrors[apiField],
          // Com erro, a dica continua visível no contador (o helper sumiria).
          counter: helperText == null ? null : Text(helperText),
          suffixIcon: suffix,
        ),
      ),
    );

    final suggestion = _wasSkuEdited
        ? ''
        : SkuSuggester.suggest(_name.text, _unit?.code ?? '');
    final showSuggestion = suggestion.isNotEmpty && suggestion != _sku.text;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.product == null ? 'Novo produto' : 'Editar produto'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            field(
              _name,
              'Nome',
              apiField: 'name',
              validator: (value) => Validators.text(
                value,
                min: Validators.nameMinLength,
                max: Validators.nameMaxLength,
              ),
              inputFormatters: [
                LengthLimitingTextInputFormatter(Validators.nameMaxLength),
              ],
              onChanged: (_) => setState(() {}),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.lg),
              child: DropdownMenu<ProductUnit>(
                initialSelection: _unit,
                focusNode: _focusNodes['unit'],
                expandedInsets: EdgeInsets.zero,
                label: const Text('Unidade'),
                errorText: _unitError ?? _serverErrors['unit'],
                dropdownMenuEntries: [
                  for (final unit in ProductUnit.values)
                    DropdownMenuEntry(
                      value: unit,
                      label: '${unit.code} — ${unit.label}',
                    ),
                ],
                onSelected: (value) => setState(() {
                  _unit = value;
                  _unitError = _validateUnit();
                  _serverErrors.remove('unit');
                }),
              ),
            ),
            field(
              _sku,
              'SKU',
              apiField: 'sku',
              validator: (value) =>
                  Validators.text(value, max: Validators.skuMaxLength),
              inputFormatters: [SkuInputFormatter()],
              onChanged: (_) => setState(() => _wasSkuEdited = true),
              helperText: showSuggestion ? 'Sugestão: $suggestion' : null,
              suffix: showSuggestion
                  ? TextButton(
                      onPressed: () => setState(() {
                        _sku.text = suggestion;
                        _serverErrors.remove('sku');
                      }),
                      child: const Text('Usar sugestão'),
                    )
                  : null,
            ),
            field(
              _price,
              'Preço (R\$)',
              apiField: 'price',
              keyboardType: TextInputType.number,
              inputFormatters: [CurrencyInputFormatter()],
              validator: CurrencyInputFormatter.validate,
              textInputAction: TextInputAction.done,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ativo'),
              value: _isActive,
              onChanged: (value) => setState(() => _isActive = value),
            ),
            const SizedBox(height: AppSpacing.lg),
            // Erro sem campo na tela (ex.: `active`), lido pelo leitor de tela.
            if (_generalError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _generalError!,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              ),
            FilledButton(
              onPressed: _isSaving ? null : _save,
              child: Text(_isSaving ? 'Salvando…' : 'Salvar'),
            ),
          ],
        ),
      ),
    );
  }
}
