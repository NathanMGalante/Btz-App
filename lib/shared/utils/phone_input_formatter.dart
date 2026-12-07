import 'package:field_orders/shared/utils/masked_input_formatter.dart';
import 'package:field_orders/shared/utils/validators.dart';

/// Telefone `(00) 0000-0000` (fixo) ou `(00) 00000-0000` (celular).
class PhoneInputFormatter extends MaskedInputFormatter {
  static const _dddLength = 2;
  // Últimos dígitos depois do hífen.
  static const _suffixLength = 4;

  @override
  String normalize(String text) {
    final digits = text.replaceAll(RegExp(r'\D'), '');
    return digits.length > Validators.phoneMaxDigits
        ? digits.substring(0, Validators.phoneMaxDigits)
        : digits;
  }

  @override
  String mask(String raw) {
    if (raw.isEmpty) return '';
    if (raw.length <= _dddLength) return '($raw';
    final ddd = raw.substring(0, _dddLength);
    final number = raw.substring(_dddLength);
    // Hífen só quando já há dígitos depois do prefixo de 4 (fixo) ou 5 (celular).
    final prefixLength = raw.length == Validators.phoneMaxDigits
        ? number.length - _suffixLength
        : _suffixLength;
    if (number.length <= prefixLength) return '($ddd) $number';
    return '($ddd) ${number.substring(0, prefixLength)}-'
        '${number.substring(prefixLength)}';
  }
}
