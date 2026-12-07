import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/shared/models/api_response.dart';
import 'package:field_orders/shared/network/api_constants.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/network/rest_client.dart';
import 'package:field_orders/shared/providers/core_providers.dart';
import 'package:field_orders/shared/utils/list_utils.dart';

/// Endpoints de pedidos (`/orders`), todos autenticados com Bearer.
/// Quem chama é o repositório (leitura) e o sync (envio da fila).
class OrdersApi {
  const OrdersApi(this._client);

  final RestClient _client;

  /// Página sem itens, mais novos primeiro; [customerUuid] filtra pelo cliente.
  Future<ApiResponse<List<Order>>> list({
    int page = 1,
    int perPage = ApiConstants.defaultPageSize,
    String? customerUuid,
  }) async {
    try {
      final response = await _client.private.get<Map<String, dynamic>>(
        '/orders',
        queryParameters: {
          'page': page,
          'per_page': perPage,
          'customer_uuid': ?customerUuid,
        },
      );
      return ApiResponse.fromMap(
        response.data!,
        (data) => ListUtils.map(data, Order.fromMap),
      );
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  /// Pedido com itens; usado no detalhe e para comparar versão no 409.
  Future<Order> get(String uuid) async {
    try {
      final response = await _client.private.get<Map<String, dynamic>>(
        '/orders/$uuid',
      );
      return _parseOrder(response.data!);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  /// [payload]: `{customer_uuid, notes, items: [{product_uuid, quantity}]}`.
  Future<Order> create(Map<String, dynamic> payload) async {
    try {
      final response = await _client.private.post<Map<String, dynamic>>(
        '/orders',
        data: payload,
      );
      return _parseOrder(response.data!);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  /// [payload]: mesmo corpo do [create] + `version`.
  Future<Order> update(String uuid, Map<String, dynamic> payload) async {
    try {
      final response = await _client.private.put<Map<String, dynamic>>(
        '/orders/$uuid',
        data: payload,
      );
      return _parseOrder(response.data!);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  /// [payload]: `{status, version}`.
  Future<Order> patchStatus(String uuid, Map<String, dynamic> payload) async {
    try {
      final response = await _client.private.patch<Map<String, dynamic>>(
        '/orders/$uuid/status',
        data: payload,
      );
      return _parseOrder(response.data!);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  /// Exclusão lógica do rascunho; [version] é a lida do servidor.
  Future<void> delete(String uuid, int version) async {
    try {
      await _client.private.delete<Map<String, dynamic>>(
        '/orders/$uuid',
        data: {'version': version},
      );
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  /// Tira o pedido do envelope `{status, message, data}`.
  static Order _parseOrder(Map<String, dynamic> body) => ApiResponse.fromMap(
    body,
    (data) => Order.fromMap(data! as Map<String, dynamic>),
  ).data;
}

final ordersApiProvider = Provider<OrdersApi>(
  (ref) => OrdersApi(ref.watch(restClientProvider)),
);
