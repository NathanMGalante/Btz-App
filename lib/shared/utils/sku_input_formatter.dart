import 'package:field_orders/shared/utils/validators.dart';
import 'package:flutter/services.dart';

class SkuInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var text = newValue.text.toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9._-]'),
      '',
    );
    if (text.length > Validators.skuMaxLength) {
      text = text.substring(0, Validators.skuMaxLength);
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
