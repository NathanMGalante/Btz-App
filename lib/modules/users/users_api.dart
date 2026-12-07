import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/shared/models/api_response.dart';
import 'package:field_orders/shared/network/api_constants.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/network/rest_client.dart';
import 'package:field_orders/shared/providers/core_providers.dart';
import 'package:field_orders/shared/utils/list_utils.dart';

/// Usuários do candidato, só leitura e sem cache (tela do admin, online).
class UsersApi {
  const UsersApi(this._client);

  final RestClient _client;

  /// Página da lista de usuários; o admin vê, vendedor não chega aqui.
  Future<ApiResponse<List<User>>> list({
    int page = 1,
    int perPage = ApiConstants.defaultPageSize,
  }) async {
    try {
      final response = await _client.public.get<Map<String, dynamic>>(
        '/candidate/users',
        queryParameters: {'page': page, 'per_page': perPage},
      );
      return ApiResponse.fromMap(
        response.data!,
        (data) => ListUtils.map(data, User.fromMap),
      );
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }
}

final usersApiProvider = Provider<UsersApi>(
  (ref) => UsersApi(ref.watch(restClientProvider)),
);
