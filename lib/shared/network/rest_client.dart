import 'dart:async';

import 'package:dio/dio.dart';
import 'package:field_orders/shared/network/api_constants.dart';
import 'package:field_orders/shared/storage/secure_storage_service.dart';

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
      ..interceptors.add(
        InterceptorsWrapper(onRequest: _addApiKey, onError: _onPublicError),
      );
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

  Stream<void> get onSessionInvalid => _sessionInvalid.stream;

  void _addApiKey(RequestOptions options, RequestInterceptorHandler handler) {
    if (_apiKey.isNotEmpty) {
      options.headers[ApiConstants.apiKeyHeader] = _apiKey;
    }
    handler.next(options);
  }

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

  void _onPublicError(DioException error, ErrorInterceptorHandler handler) {
    if (error.response?.statusCode == ApiConstants.unauthorizedStatus &&
        error.requestOptions.path != '/auth/login') {
      _sessionInvalid.add(null);
    }
    handler.next(error);
  }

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

  Future<void> dispose() async {
    public.close();
    private.close();
    await _sessionInvalid.close();
  }
}
