import 'package:dio/dio.dart';

class ApiException implements Exception {
  const ApiException({
    required this.status,
    required this.message,
    this.errors,
  });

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

  final Map<String, List<String>>? errors;

  bool get isNetworkError => status == null;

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
