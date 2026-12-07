import 'package:intl/intl.dart';
import 'package:field_orders/shared/utils/cnpj_input_formatter.dart';
import 'package:field_orders/shared/utils/validators.dart';

/// Formatação de texto para a tela no padrão brasileiro (datas,
/// CNPJ e código curto do pedido).
abstract final class Formatters {
  static final _date = DateFormat('dd/MM/yyyy', 'pt_BR');
  static final _time = DateFormat('HH:mm', 'pt_BR');

  static const _daysInWeek = 7;

  /// `agora`, `há 5 min`, `há 2 h`, `ontem`, `há 3 dias` ou `dd/MM/yyyy`.
  static String relativeDate(DateTime date, {DateTime? now}) {
    final local = date.toLocal();
    final reference = (now ?? DateTime.now()).toLocal();
    final diff = reference.difference(local);
    if (diff.isNegative || diff.inMinutes < 1) return 'agora';
    if (diff.inHours < 1) return 'há ${diff.inMinutes} min';
    final days = DateTime(
      reference.year,
      reference.month,
      reference.day,
    ).difference(DateTime(local.year, local.month, local.day)).inDays;
    if (days == 0) return 'há ${diff.inHours} h';
    if (days == 1) return 'ontem, ${_time.format(local)}';
    if (days < _daysInWeek) return 'há $days dias';
    return _date.format(local);
  }

  /// `05/12/2026 14:30` no horário local.
  static String dateTime(DateTime date) {
    final local = date.toLocal();
    return '${_date.format(local)} ${_time.format(local)}';
  }

  /// Código curto do pedido pelos 6 últimos hex do uuid do servidor:
  /// `…-8c2e4fa3f921` → `#A3F9-21`. O início do UUIDv7 é o horário, igual
  /// em pedidos criados juntos; o fim é aleatório.
  static String shortCode(String uuid) {
    final tail = uuid.substring(uuid.length - 6);
    return '#${tail.substring(0, 4)}-${tail.substring(4)}'.toUpperCase();
  }

  /// `12345678000190` → `12.345.678/0001-90`; alfanumérico também
  /// (`12ABC34501DE35` → `12.ABC.345/01DE-35`). Outro tamanho volta como veio.
  static String cnpj(String value) {
    final digits = value.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    if (digits.length != Validators.cnpjLength) return value;
    return CnpjInputFormatter().mask(digits);
  }
}
