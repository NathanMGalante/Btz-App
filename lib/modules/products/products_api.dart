import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/shared/models/api_response.dart';
import 'package:field_orders/shared/network/api_constants.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/network/rest_client.dart';
import 'package:field_orders/shared/providers/core_providers.dart';
import 'package:field_orders/shared/utils/list_utils.dart';

/// Endpoints de produtos do candidato (`/candidate/products`), só com X-Api-Key.
class ProductsApi {
  const ProductsApi(this._client);

  final RestClient _client;

  /// Página do servidor; [search] vazio é ignorado.
  Future<ApiResponse<List<Product>>> list({
    int page = 1,
    int perPage = ApiConstants.defaultPageSize,
    String? search,
  }) async {
    try {
      final response = await _client.public.get<Map<String, dynamic>>(
        '/candidate/products',
        queryParameters: {
          'page': page,
          'per_page': perPage,
          if (search != null && search.trim().isNotEmpty)
            'search': search.trim(),
        },
      );
      return ApiResponse.fromMap(
        response.data!,
        (data) => ListUtils.map(data, Product.fromMap),
      );
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<Product> get(String uuid) async {
    try {
      final response = await _client.public.get<Map<String, dynamic>>(
        '/candidate/products/$uuid',
      );
      return _parseProduct(response.data!);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  /// Devolve o registro criado, já com `uuid`, para ir ao cache.
  Future<Product> create(Map<String, dynamic> payload) async {
    try {
      final response = await _client.public.post<Map<String, dynamic>>(
        '/candidate/products',
        data: payload,
      );
      return _parseProduct(response.data!);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<Product> update(String uuid, Map<String, dynamic> payload) async {
    try {
      final response = await _client.public.put<Map<String, dynamic>>(
        '/candidate/products/$uuid',
        data: payload,
      );
      return _parseProduct(response.data!);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  /// Exclusão lógica: libera o sku; pedidos antigos mantêm o item.
  Future<void> delete(String uuid) async {
    try {
      await _client.public.delete<Map<String, dynamic>>(
        '/candidate/products/$uuid',
      );
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  /// Tira o registro do envelope `{status, message, data}`.
  static Product _parseProduct(Map<String, dynamic> body) =>
      ApiResponse.fromMap(
        body,
        (data) => Product.fromMap(data! as Map<String, dynamic>),
      ).data;
}

final productsApiProvider = Provider<ProductsApi>(
  (ref) => ProductsApi(ref.watch(restClientProvider)),
);
