import 'package:field_orders/shared/utils/cnpj_input_formatter.dart';
import 'package:field_orders/shared/utils/validators.dart';
import 'package:intl/intl.dart';

abstract final class Formatters {
  static final _date = DateFormat('dd/MM/yyyy', 'pt_BR');
  static final _time = DateFormat('HH:mm', 'pt_BR');

  static const _daysInWeek = 7;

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

  static String dateTime(DateTime date) {
    final local = date.toLocal();
    return '${_date.format(local)} ${_time.format(local)}';
  }

  static String shortCode(String uuid) {
    final tail = uuid.substring(uuid.length - 6);
    return '#${tail.substring(0, 4)}-${tail.substring(4)}'.toUpperCase();
  }

  static String cnpj(String value) {
    final digits = value.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    if (digits.length != Validators.cnpjLength) return value;
    return CnpjInputFormatter().mask(digits);
  }
}
