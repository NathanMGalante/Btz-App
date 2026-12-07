/// Validações de formulário com os limites do OpenAPI da BTZ. Cada função
/// devolve a mensagem de erro em pt-BR ou `null` se o valor é válido.
abstract final class Validators {
  static const nameMinLength = 2;
  static const nameMaxLength = 150;
  static const cityMinLength = 2;
  static const cityMaxLength = 100;
  static const skuMaxLength = 40;
  static const emailMaxLength = 254;
  static const passwordMaxLength = 72;
  static const notesMaxLength = 1000;
  static const quantityMin = 1;
  static const quantityMax = 9999;

  /// `search` das listagens: clientes exigem 2 caracteres; ambos aceitam 150.
  static const searchMinLength = 2;
  static const searchMaxLength = 150;

  /// `maxItems` de `items` no pedido.
  static const orderItemsMax = 100;
  static const phoneMinDigits = 10;
  static const phoneMaxDigits = 11;
  static const cnpjLength = 14;

  /// Os 12 primeiros caracteres do CNPJ; os 2 últimos são os dígitos verificadores.
  static const cnpjBaseLength = 12;

  static const requiredMessage = 'Campo obrigatório';

  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  /// Texto obrigatório (com trim) entre [min] e [max] caracteres.
  static String? text(String? value, {int min = 1, required int max}) {
    final length = (value ?? '').trim().length;
    if (length == 0) return requiredMessage;
    if (length < min) return 'Mínimo de $min caracteres';
    if (length > max) return 'Máximo de $max caracteres';
    return null;
  }

  static String? email(String? value) {
    final email = (value ?? '').trim();
    if (email.isEmpty) return 'Informe o e-mail';
    if (email.length > emailMaxLength) {
      return 'Máximo de $emailMaxLength caracteres';
    }
    return _email.hasMatch(email) ? null : 'E-mail inválido';
  }

  static String? password(String? value) {
    final password = value ?? '';
    if (password.isEmpty) return 'Informe a senha';
    if (password.length > passwordMaxLength) {
      return 'Máximo de $passwordMaxLength caracteres';
    }
    return null;
  }

  static String? cnpj(String? value) {
    if ((value ?? '').trim().isEmpty) return requiredMessage;
    return isValidCnpj(value!) ? null : 'CNPJ inválido';
  }

  /// Opcional: vazio passa; preenchido precisa de DDD + número.
  static String? phone(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '').length;
    if (digits == 0) return null;
    return digits == phoneMinDigits || digits == phoneMaxDigits
        ? null
        : 'Telefone deve ter 10 ou 11 dígitos';
  }

  /// CNPJ numérico ou alfanumérico, com ou sem máscara. Cada caractere vale
  /// `código ASCII − 48` (dígito = ele mesmo, `A` = 17) e os pesos são os do
  /// CNPJ numérico. Todos os caracteres iguais é inválido.
  static bool isValidCnpj(String value) {
    final cnpj = value.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    if (!RegExp(r'^[A-Z0-9]{12}\d{2}$').hasMatch(cnpj)) return false;
    if (cnpj.split('').toSet().length == 1) return false;
    final base = cnpj.substring(0, cnpjBaseLength);
    final first = _cnpjCheckDigit(base);
    final second = _cnpjCheckDigit('$base$first');
    return cnpj.endsWith('$first$second');
  }

  static const _asciiZero = 48;
  static const _cnpjMaxWeight = 9;
  static const _cnpjMinWeight = 2;
  static const _mod = 11;

  /// Pesos de 2 a 9 da direita para a esquerda; resto < 2 vira 0.
  static int _cnpjCheckDigit(String chars) {
    var sum = 0;
    var weight = _cnpjMinWeight;
    for (final code in chars.codeUnits.reversed) {
      sum += (code - _asciiZero) * weight;
      weight = weight == _cnpjMaxWeight ? _cnpjMinWeight : weight + 1;
    }
    final rest = sum % _mod;
    return rest < _cnpjMinWeight ? 0 : _mod - rest;
  }
}
