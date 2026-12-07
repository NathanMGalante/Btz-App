import 'package:flutter/services.dart';

/// Base das máscaras de digitação (CNPJ, telefone): guarda só os caracteres
/// úteis ([normalize]) e redesenha a máscara ([mask]) a cada tecla.
abstract class MaskedInputFormatter extends TextInputFormatter {
  /// Caracteres úteis do texto, já limitados ao tamanho máximo.
  String normalize(String text);

  /// Máscara aplicada sobre os caracteres úteis, mesmo incompletos.
  String mask(String raw);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var raw = normalize(newValue.text);
    // Backspace sobre um separador da máscara apaga o caractere anterior.
    final deletedSeparator =
        newValue.text.length < oldValue.text.length &&
        raw == normalize(oldValue.text);
    if (deletedSeparator && raw.isNotEmpty) {
      raw = raw.substring(0, raw.length - 1);
    }
    final text = mask(raw);
    // Cursor sempre no fim, como no campo de preço.
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
