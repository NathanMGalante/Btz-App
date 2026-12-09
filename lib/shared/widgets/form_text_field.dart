import 'package:flutter/services.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class FormTextField extends StatelessWidget {
  const FormTextField({
    required this.controller,
    required this.label,
    required this.onChanged,
    this.focusNode,
    this.errorText,
    this.validator,
    this.keyboardType,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.none,
    this.textInputAction = TextInputAction.next,
    this.helperText,
    this.suffix,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final ValueChanged<String> onChanged;
  final FocusNode? focusNode;
  final String? errorText;
  final FormFieldValidator<String>? validator;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization textCapitalization;
  final TextInputAction textInputAction;
  final String? helperText;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.lg),
    child: TextFormField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      textCapitalization: textCapitalization,
      textInputAction: textInputAction,
      validator: validator,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(
        labelText: label,
        errorText: errorText,
        counter: helperText == null ? null : Text(helperText!),
        suffixIcon: suffix,
      ),
    ),
  );
}
