/// Ciclo do pedido: rascunho → enviado → faturado.
enum OrderStatus {
  draft('Rascunho'),
  sent('Enviado'),
  invoiced('Faturado');

  const OrderStatus(this.label);

  final String label;

  /// Única transição permitida a partir deste status; `null` no fim do fluxo.
  OrderStatus? get next => switch (this) {
    draft => sent,
    sent => invoiced,
    invoiced => null,
  };
}
