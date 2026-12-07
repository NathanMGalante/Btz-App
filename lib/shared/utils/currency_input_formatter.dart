import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

/// Preço no estilo app de banco: só dígitos, preenchidos da direita para a
/// esquerda (`1` → `0,01`, `12` → `0,12`, `1234` → `12,34`).
class CurrencyInputFormatter extends TextInputFormatter {
  /// Até 99.999.999,99 (máximo da API).
  static const maxDigits = 10;

  static final _format = NumberFormat('#,##0.00', 'pt_BR');

  /// `18.9` → `18,90`; nulo → `0,00`.
  static String fromValue(num? value) => _format.format(value ?? 0);

  /// `1.234,56` → `1234.56`.
  static num toValue(String text) => _cents(text) / 100;

  /// Preço zerado é recusado pela API (mínimo 0,01).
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
    // Cursor sempre no fim: o valor cresce/diminui pela direita.
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
