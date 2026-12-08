import 'package:field_orders/shared/utils/cnpj_input_formatter.dart';
import 'package:field_orders/shared/utils/validators.dart';
import 'package:intl/intl.dart';

abstract final class Formatters {
  static final _date = DateFormat('dd/MM/yyyy', 'pt_BR');
  static final _time = DateFormat('HH:mm', 'pt_BR');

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
