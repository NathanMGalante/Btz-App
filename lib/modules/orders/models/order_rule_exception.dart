/// Regra de negócio violada antes de gravar; [message] vai direto para a UI.
class OrderRuleException implements Exception {
  const OrderRuleException(this.message);

  final String message;

  @override
  String toString() => 'OrderRuleException(message: $message)';
}
