import 'package:flutter/foundation.dart';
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
import 'package:field_orders/shared/widgets/form_text_field.dart';

class ProductFormPage extends ConsumerStatefulWidget {
  const ProductFormPage({super.key, this.product});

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

  late bool _wasSkuEdited = widget.product != null;

  late final _price = TextEditingController(
    text: CurrencyInputFormatter.fromValue(widget.product?.price),
  );
  late bool _isActive = widget.product?.isActive ?? true;

  bool _isSaving = false;

  Map<String, String> _serverErrors = {};
  String? _generalError;

  final _focusNodes = {
    for (final field in ['name', 'unit', 'sku', 'price']) field: FocusNode(),
  };

  late final List<Object?> _initialValues;

  List<Object?> get _values => [
    _name.text.trim(),
    _unit,
    _sku.text.trim(),
    _price.text.trim(),
    _isActive,
  ];

  @override
  void initState() {
    super.initState();
    _initialValues = _values;
  }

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

  String? _validateUnit() => _unit == null ? Validators.requiredMessage : null;

  Future<void> _save() async {
    if (widget.product != null && listEquals(_values, _initialValues)) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _unitError = _validateUnit());
    if (!_formKey.currentState!.validate() || _unitError != null) return;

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
    if (errors != null) {
      _showServerErrors(errors);
      return;
    }
    Navigator.of(context).pop(product);
  }

  @override
  Widget build(BuildContext context) {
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
            FormTextField(
              controller: _name,
              label: 'Nome',
              focusNode: _focusNodes['name'],
              errorText: _serverErrors['name'],
              onChanged: (_) {
                _clearServerError('name');
                setState(() {});
              },
              validator: (value) => Validators.text(
                value,
                min: Validators.nameMinLength,
                max: Validators.nameMaxLength,
              ),
              inputFormatters: [
                LengthLimitingTextInputFormatter(Validators.nameMaxLength),
              ],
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
            FormTextField(
              controller: _sku,
              label: 'SKU',
              focusNode: _focusNodes['sku'],
              errorText: _serverErrors['sku'],
              onChanged: (_) {
                _clearServerError('sku');
                setState(() => _wasSkuEdited = true);
              },
              validator: (value) =>
                  Validators.text(value, max: Validators.skuMaxLength),
              inputFormatters: [SkuInputFormatter()],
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
            FormTextField(
              controller: _price,
              label: 'Preço (R\$)',
              focusNode: _focusNodes['price'],
              errorText: _serverErrors['price'],
              onChanged: (_) => _clearServerError('price'),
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
