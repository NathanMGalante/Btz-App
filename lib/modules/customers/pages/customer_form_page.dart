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

/// Cadastro e edição de cliente. Salva no aparelho (funciona offline) e o
/// sync envia depois; recusa do servidor aparece no detalhe do cliente.
class CustomerFormPage extends ConsumerStatefulWidget {
  const CustomerFormPage({super.key, this.customer});

  /// Nulo = novo cliente.
  final Customer? customer;

  @override
  ConsumerState<CustomerFormPage> createState() => _CustomerFormPageState();
}

class _CustomerFormPageState extends ConsumerState<CustomerFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.customer?.name);
  // CNPJ e telefone salvos sem máscara aparecem já mascarados.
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

  // Recusa do servidor ao salvar: por campo da API (some ao editar o campo)
  // e geral para campo sem lugar na tela ou erro sem resposta de validação.
  Map<String, String> _serverErrors = {};
  String? _generalError;

  // Na ordem da tela, para focar o primeiro campo com erro.
  final _focusNodes = {
    for (final field in ['name', 'document', 'city', 'state', 'phone'])
      field: FocusNode(),
  };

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

  /// Obrigatória; UF antiga fora da lista precisa ser trocada.
  String? _validateState() {
    if (_state == null) return Validators.requiredMessage;
    return brazilianStates.contains(_state) ? null : 'Escolha uma UF da lista';
  }

  static String? _optional(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  /// Valida, salva no aparelho e volta com o cliente; o sync envia depois.
  Future<void> _save() async {
    setState(() => _stateError = _validateState());
    if (!_formKey.currentState!.validate() || _stateError != null) return;

    // Novo cliente: o repositório gera o uuid temporário; aqui só preenchem o modelo.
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
    // Recusado (ex.: CNPJ duplicado): continua no formulário com o erro.
    if (errors != null) {
      _showServerErrors(errors);
      return;
    }
    Navigator.of(context).pop(customer);
  }

  @override
  Widget build(BuildContext context) {
    // Campo de texto padrão do formulário.
    Widget field(
      TextEditingController controller,
      String label, {
      required String apiField,
      required FormFieldValidator<String> validator,
      TextInputType? keyboardType,
      List<TextInputFormatter>? inputFormatters,
      TextCapitalization textCapitalization = TextCapitalization.none,
      TextInputAction textInputAction = TextInputAction.next,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: TextFormField(
        controller: controller,
        focusNode: _focusNodes[apiField],
        onChanged: (_) => _clearServerError(apiField),
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        textCapitalization: textCapitalization,
        textInputAction: textInputAction,
        validator: validator,
        // Cada campo só valida após sua própria interação (ou ao salvar).
        autovalidateMode: AutovalidateMode.onUserInteraction,
        decoration: InputDecoration(
          labelText: label,
          errorText: _serverErrors[apiField],
        ),
      ),
    );

    // UF antiga fora da lista continua visível até ser trocada.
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
            field(
              _name,
              'Razão social',
              apiField: 'name',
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
            // Teclado de texto: o CNPJ alfanumérico tem letras.
            field(
              _document,
              'CNPJ',
              apiField: 'document',
              validator: Validators.cnpj,
              inputFormatters: [CnpjInputFormatter()],
              textCapitalization: TextCapitalization.characters,
            ),
            field(
              _city,
              'Cidade',
              apiField: 'city',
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
            field(
              _phone,
              'Telefone (opcional)',
              apiField: 'phone',
              validator: Validators.phone,
              keyboardType: TextInputType.phone,
              inputFormatters: [PhoneInputFormatter()],
              textInputAction: TextInputAction.done,
            ),
            // Erro sem campo na tela, lido pelo leitor de tela.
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
