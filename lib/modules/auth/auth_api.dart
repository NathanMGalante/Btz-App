import 'package:dio/dio.dart';
import 'package:field_orders/modules/auth/models/auth.dart';
import 'package:field_orders/shared/models/api_response.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/network/rest_client.dart';
import 'package:field_orders/shared/providers/core_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AuthApi {
  const AuthApi(this._client);

  final RestClient _client;

  Future<Auth> login({required String email, required String password}) async {
    try {
      final response = await _client.public.post<Map<String, dynamic>>(
        '/auth/login',
        data: {'email': email, 'password': password},
      );
      return ApiResponse.fromMap(
        response.data!,
        (data) => Auth.fromMap(data! as Map<String, dynamic>),
      ).data;
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<void> logout() async {
    try {
      await _client.private.post<void>('/auth/logout');
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }
}

final authApiProvider = Provider<AuthApi>(
  (ref) => AuthApi(ref.watch(restClientProvider)),
);
