import 'package:flutter/services.dart';

abstract class MaskedInputFormatter extends TextInputFormatter {
  String normalize(String text);

  String mask(String raw);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var raw = normalize(newValue.text);

    final deletedSeparator =
        newValue.text.length < oldValue.text.length &&
        raw == normalize(oldValue.text);
    if (deletedSeparator && raw.isNotEmpty) {
      raw = raw.substring(0, raw.length - 1);
    }
    final text = mask(raw);

    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
