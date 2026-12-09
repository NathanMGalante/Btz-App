class OrderRuleException implements Exception {
  const OrderRuleException(this.message);

  final String message;

  @override
  String toString() => 'OrderRuleException(message: $message)';
}
