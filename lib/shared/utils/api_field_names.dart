abstract final class ApiFieldNames {
  static const _names = {
    'unit': 'unidade',
    'name': 'nome',
    'document': 'CNPJ',
    'city': 'cidade',
    'state': 'UF',
    'phone': 'telefone',
    'sku': 'SKU',
    'price': 'preço',
    'notes': 'observação',
    'quantity': 'quantidade',
    'email': 'e-mail',
    'password': 'senha',
  };

  static final _pattern = RegExp('\\b(${_names.keys.join('|')})\\b');

  static String translate(String message) =>
      message.replaceAllMapped(_pattern, (match) => _names[match[1]]!);

  static Map<String, String> translateErrors(
    Map<String, List<String>> errors,
  ) => {
    for (final MapEntry(:key, :value) in errors.entries)
      if (value.isNotEmpty) key: translate(value.first),
  };
}
