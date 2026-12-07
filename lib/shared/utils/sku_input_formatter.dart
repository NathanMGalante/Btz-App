import 'package:flutter/services.dart';
import 'package:field_orders/shared/utils/validators.dart';

/// SKU como o servidor grava: só letras, números, `-`, `_` e `.`, em maiúsculas.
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
