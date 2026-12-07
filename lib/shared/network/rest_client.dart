import 'dart:async';

import 'package:dio/dio.dart';
import 'package:field_orders/shared/network/api_constants.dart';
import 'package:field_orders/shared/storage/secure_storage_service.dart';

/// Dio único do app (uma instância via `restClientProvider`).
/// [public]: só X-Api-Key. [private]: X-Api-Key + Bearer; 401 emite [onSessionInvalid].
class RestClient {
  RestClient(this._storage, [this._apiKey = ApiConstants.apiKey]) {
    final options = BaseOptions(
      baseUrl: ApiConstants.baseUrl,
      connectTimeout: ApiConstants.connectTimeout,
      receiveTimeout: ApiConstants.receiveTimeout,
      sendTimeout: ApiConstants.sendTimeout,
      contentType: Headers.jsonContentType,
      responseType: ResponseType.json,
      headers: const {'Accept': Headers.jsonContentType},
    );
    public = Dio(options)
      ..interceptors.add(InterceptorsWrapper(onRequest: _addApiKey));
    private = Dio(options)
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: _addApiKeyAndToken,
          onError: _onPrivateError,
        ),
      );
  }

  final SecureStorageService _storage;
  final String _apiKey;
  final _sessionInvalid = StreamController<void>.broadcast();

  late final Dio public;
  late final Dio private;

  /// Dispara em 401 do [private]. Não apaga nada: quem ouve decide (ir ao login).
  Stream<void> get onSessionInvalid => _sessionInvalid.stream;

  /// Rotas públicas (login): só a chave da API.
  void _addApiKey(RequestOptions options, RequestInterceptorHandler handler) {
    if (_apiKey.isNotEmpty) {
      options.headers[ApiConstants.apiKeyHeader] = _apiKey;
    }
    handler.next(options);
  }

  /// Rotas autenticadas: chave da API e token da sessão.
  Future<void> _addApiKeyAndToken(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await _storage.getToken();
    if (_apiKey.isNotEmpty) {
      options.headers[ApiConstants.apiKeyHeader] = _apiKey;
    }
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }

  /// Avisa 401 e repassa o erro para quem chamou tratar. 401 de requisição
  /// feita com token que não é mais o atual (logout/troca de usuário) não
  /// derruba a sessão nova.
  Future<void> _onPrivateError(
    DioException error,
    ErrorInterceptorHandler handler,
  ) async {
    if (error.response?.statusCode == ApiConstants.unauthorizedStatus) {
      final token = await _storage.getToken();
      final sentAuthorization = error.requestOptions.headers['Authorization'];
      if (sentAuthorization == (token == null ? null : 'Bearer $token')) {
        _sessionInvalid.add(null);
      }
    }
    handler.next(error);
  }

  /// Fecha as conexões e o stream de sessão.
  Future<void> dispose() async {
    public.close();
    private.close();
    await _sessionInvalid.close();
  }
}
