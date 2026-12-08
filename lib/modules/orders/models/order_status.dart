enum OrderStatus {
  draft('Rascunho'),
  sent('Enviado'),
  invoiced('Faturado');

  const OrderStatus(this.label);

  final String label;

  OrderStatus? get next => switch (this) {
    draft => sent,
    sent => invoiced,
    invoiced => null,
  };
}
