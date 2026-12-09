import 'package:field_orders/shared/utils/masked_input_formatter.dart';
import 'package:field_orders/shared/utils/validators.dart';

class PhoneInputFormatter extends MaskedInputFormatter {
  static const _dddLength = 2;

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

    final prefixLength = raw.length == Validators.phoneMaxDigits
        ? number.length - _suffixLength
        : _suffixLength;
    if (number.length <= prefixLength) return '($ddd) $number';
    return '($ddd) ${number.substring(0, prefixLength)}-'
        '${number.substring(prefixLength)}';
  }
}
