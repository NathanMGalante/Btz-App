import 'package:field_orders/shared/utils/masked_input_formatter.dart';
import 'package:field_orders/shared/utils/validators.dart';

/// CNPJ `XX.XXX.XXX/XXXX-XX`, numérico ou alfanumérico (padrão novo da
/// Receita): 12 primeiros caracteres A-Z/0-9, 2 dígitos verificadores.
class CnpjInputFormatter extends MaskedInputFormatter {
  // Posição do caractere útil → separador que vem antes dele.
  static const _separators = {2: '.', 5: '.', 8: '/', 12: '-'};

  @override
  String normalize(String text) {
    final buffer = StringBuffer();
    for (final char in text.toUpperCase().split('')) {
      if (buffer.length == Validators.cnpjLength) break;
      final isBase = buffer.length < Validators.cnpjBaseLength;
      if (RegExp(isBase ? '[A-Z0-9]' : '[0-9]').hasMatch(char)) {
        buffer.write(char);
      }
    }
    return buffer.toString();
  }

  @override
  String mask(String raw) {
    final buffer = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      buffer
        ..write(_separators[i] ?? '')
        ..write(raw[i]);
    }
    return buffer.toString();
  }
}
