/// Unidades aceitas pela API (enum `unit` do OpenAPI); a API recebe a sigla.
enum ProductUnit {
  un('UN', 'Unidade'),
  box('BOX', 'Caixa'),
  kg('KG', 'Quilograma');

  const ProductUnit(this.code, this.label);

  /// Sigla enviada e recebida pela API.
  final String code;
  final String label;

  /// Unidade da sigla; `null` se a sigla não está no enum da API.
  static ProductUnit? fromCode(String? code) =>
      values.where((unit) => unit.code == code).firstOrNull;
}
