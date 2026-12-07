import 'package:intl/intl.dart';

/// Formatação de moeda para a tela no padrão brasileiro.
abstract final class CurrencyUtils {
  static final _currency = NumberFormat.currency(
    locale: 'pt_BR',
    symbol: r'R$',
  );

  /// `1944.5` → `R$ 1.944,50`.
  static String format(num value) => _currency.format(value);
}
