import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class CurrencyInputFormatter extends TextInputFormatter {
  static const maxDigits = 10;

  static final _format = NumberFormat('#,##0.00', 'pt_BR');

  static String fromValue(num? value) => _format.format(value ?? 0);

  static num toValue(String text) => _cents(text) / 100;

  static String? validate(String? text) =>
      _cents(text ?? '') > 0 ? null : 'Preço mínimo R\$ 0,01';

  static int _cents(String text) =>
      int.tryParse(text.replaceAll(RegExp(r'\D'), '')) ?? 0;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text
        .replaceAll(RegExp(r'\D'), '')
        .replaceFirst(RegExp('^0+'), '');
    if (digits.length > maxDigits) return oldValue;
    final text = _format.format(_cents(digits) / 100);

    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
