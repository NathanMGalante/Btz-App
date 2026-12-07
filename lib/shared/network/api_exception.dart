import 'package:dio/dio.dart';

/// Erro da API no envelope `{status, message, errors}`.
/// [status] é nulo quando não houve resposta (sem conexão, timeout).
class ApiException implements Exception {
  const ApiException({
    required this.status,
    required this.message,
    this.errors,
  });

  /// Converte o erro do Dio lendo o envelope quando o servidor respondeu.
  /// O status é o HTTP real: o `status` do corpo pode divergir dele.
  factory ApiException.fromDio(DioException error) {
    final data = error.response?.data;
    if (data is Map<String, dynamic>) {
      return ApiException(
        status: error.response?.statusCode ?? data['status'] as int?,
        message: (data['message'] as String?) ?? _fallbackMessage,
        errors: _parseErrors(data['errors']),
      );
    }
    return ApiException(
      status: error.response?.statusCode,
      message: error.response == null ? _offlineMessage : _fallbackMessage,
    );
  }

  static const _fallbackMessage = 'Não foi possível concluir. Tente novamente.';
  static const _offlineMessage = 'Sem conexão com o servidor.';

  final int? status;
  final String message;

  /// Erros de validação por campo (422), ex.: `{'email': ['inválido']}`.
  final Map<String, List<String>>? errors;

  /// Sem resposta do servidor: o sync para e tenta de novo depois.
  bool get isNetworkError => status == null;

  /// Aceita mensagem única ou lista por campo.
  static Map<String, List<String>>? _parseErrors(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    return raw.map(
      (field, messages) => MapEntry(
        field,
        messages is List
            ? messages.map((m) => m.toString()).toList()
            : [messages.toString()],
      ),
    );
  }

  @override
  String toString() =>
      'ApiException(status: $status, message: $message, errors: $errors)';
}
