enum ProductUnit {
  un('UN', 'Unidade'),
  box('BOX', 'Caixa'),
  kg('KG', 'Quilograma');

  const ProductUnit(this.code, this.label);

  final String code;
  final String label;

  static ProductUnit? fromCode(String? code) =>
      values.where((unit) => unit.code == code).firstOrNull;
}
