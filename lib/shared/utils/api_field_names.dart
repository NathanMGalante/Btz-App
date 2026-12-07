/// Nome em pt-BR dos atributos que a API cita nas mensagens de validação
/// (`O valor selecionado para unit é inválido.` → `... para unidade ...`).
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

  /// Troca os atributos em inglês da [message] pelo nome do campo na tela.
  static String translate(String message) =>
      message.replaceAllMapped(_pattern, (match) => _names[match[1]]!);

  /// Primeira mensagem de cada campo da API, traduzida; chave = campo da API.
  static Map<String, String> translateErrors(
    Map<String, List<String>> errors,
  ) => {
    for (final MapEntry(:key, :value) in errors.entries)
      if (value.isNotEmpty) key: translate(value.first),
  };
}
