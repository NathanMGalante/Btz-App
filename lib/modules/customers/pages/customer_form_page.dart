import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/customers/customers_controller.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/shared/constants/brazilian_states.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/cnpj_input_formatter.dart';
import 'package:field_orders/shared/utils/formatters.dart';
import 'package:field_orders/shared/utils/phone_input_formatter.dart';
import 'package:field_orders/shared/utils/validators.dart';
import 'package:field_orders/shared/widgets/form_text_field.dart';

class CustomerFormPage extends ConsumerStatefulWidget {
  const CustomerFormPage({super.key, this.customer});

  final Customer? customer;

  @override
  ConsumerState<CustomerFormPage> createState() => _CustomerFormPageState();
}

class _CustomerFormPageState extends ConsumerState<CustomerFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.customer?.name);
  late final _document = TextEditingController(
    text: Formatters.cnpj(widget.customer?.document ?? ''),
  );
  late final _city = TextEditingController(text: widget.customer?.city);
  late String? _state = widget.customer?.state;
  String? _stateError;
  late final _phone = TextEditingController(
    text: _phoneFormatter.mask(
      _phoneFormatter.normalize(widget.customer?.phone ?? ''),
    ),
  );

  static final _phoneFormatter = PhoneInputFormatter();

  bool _isSaving = false;

  Map<String, String> _serverErrors = {};
  String? _generalError;

  final _focusNodes = {
    for (final field in ['name', 'document', 'city', 'state', 'phone'])
      field: FocusNode(),
  };

  late final List<Object?> _initialValues;

  List<Object?> get _values => [
    _name.text.trim(),
    _document.text.trim(),
    _city.text.trim(),
    _state,
    _phone.text.trim(),
  ];

  @override
  void initState() {
    super.initState();
    _initialValues = _values;
  }

  @override
  void dispose() {
    _name.dispose();
    _document.dispose();
    _city.dispose();
    _phone.dispose();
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

  String? _validateState() {
    if (_state == null) return Validators.requiredMessage;
    return brazilianStates.contains(_state) ? null : 'Escolha uma UF da lista';
  }

  static String? _optional(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  Future<void> _save() async {
    if (widget.customer != null && listEquals(_values, _initialValues)) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _stateError = _validateState());
    if (!_formKey.currentState!.validate() || _stateError != null) return;

    final base =
        widget.customer ??
        Customer(uuid: '', name: '', document: '', createdAt: DateTime.now());
    final customer = base.copyWith(
      name: _name.text.trim(),
      document: _document.text.trim(),
      city: _city.text.trim(),
      state: _state,
      phone: _optional(_phone),
      shouldClearPhone: _optional(_phone) == null,
    );

    setState(() {
      _isSaving = true;
      _serverErrors = {};
      _generalError = null;
    });
    final Map<String, String>? errors;
    try {
      errors = await ref
          .read(customersControllerProvider.notifier)
          .save(customer, isNew: widget.customer == null);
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
    Navigator.of(context).pop(customer);
  }

  @override
  Widget build(BuildContext context) {
    final states = [
      ...brazilianStates,
      if (_state != null && !brazilianStates.contains(_state)) _state!,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.customer == null ? 'Novo cliente' : 'Editar cliente',
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            FormTextField(
              controller: _name,
              label: 'Razão social',
              focusNode: _focusNodes['name'],
              errorText: _serverErrors['name'],
              onChanged: (_) => _clearServerError('name'),
              validator: (value) => Validators.text(
                value,
                min: Validators.nameMinLength,
                max: Validators.nameMaxLength,
              ),
              inputFormatters: [
                LengthLimitingTextInputFormatter(Validators.nameMaxLength),
              ],
              textCapitalization: TextCapitalization.words,
            ),
            FormTextField(
              controller: _document,
              label: 'CNPJ',
              focusNode: _focusNodes['document'],
              errorText: _serverErrors['document'],
              onChanged: (_) => _clearServerError('document'),
              validator: Validators.cnpj,
              inputFormatters: [CnpjInputFormatter()],
              textCapitalization: TextCapitalization.characters,
            ),
            FormTextField(
              controller: _city,
              label: 'Cidade',
              focusNode: _focusNodes['city'],
              errorText: _serverErrors['city'],
              onChanged: (_) => _clearServerError('city'),
              validator: (value) => Validators.text(
                value,
                min: Validators.cityMinLength,
                max: Validators.cityMaxLength,
              ),
              inputFormatters: [
                LengthLimitingTextInputFormatter(Validators.cityMaxLength),
              ],
              textCapitalization: TextCapitalization.words,
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.lg),
              child: DropdownMenu<String>(
                initialSelection: _state,
                focusNode: _focusNodes['state'],
                expandedInsets: EdgeInsets.zero,
                label: const Text('UF'),
                errorText: _stateError ?? _serverErrors['state'],
                dropdownMenuEntries: [
                  for (final state in states)
                    DropdownMenuEntry(value: state, label: state),
                ],
                onSelected: (value) => setState(() {
                  _state = value;
                  _stateError = _validateState();
                  _serverErrors.remove('state');
                }),
              ),
            ),
            FormTextField(
              controller: _phone,
              label: 'Telefone (opcional)',
              focusNode: _focusNodes['phone'],
              errorText: _serverErrors['phone'],
              onChanged: (_) => _clearServerError('phone'),
              validator: Validators.phone,
              keyboardType: TextInputType.phone,
              inputFormatters: [PhoneInputFormatter()],
              textInputAction: TextInputAction.done,
            ),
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
