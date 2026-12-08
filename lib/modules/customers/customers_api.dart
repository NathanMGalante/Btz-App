import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/shared/models/api_response.dart';
import 'package:field_orders/shared/network/api_constants.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/network/rest_client.dart';
import 'package:field_orders/shared/providers/core_providers.dart';
import 'package:field_orders/shared/utils/validators.dart';
import 'package:field_orders/shared/utils/list_utils.dart';

class CustomersApi {
  const CustomersApi(this._client);

  final RestClient _client;

  Future<ApiResponse<List<Customer>>> list({
    int page = 1,
    int perPage = ApiConstants.defaultPageSize,
    String? search,
    String? document,
    String? state,
  }) async {
    try {
      final response = await _client.public.get<Map<String, dynamic>>(
        '/candidate/customers',
        queryParameters: {
          'page': page,
          'per_page': perPage,
          if (search != null &&
              search.trim().length >= Validators.searchMinLength)
            'search': search.trim(),
          'document': ?document,
          'state': ?state,
        },
      );
      return ApiResponse.fromMap(
        response.data!,
        (data) => ListUtils.map(data, Customer.fromMap),
      );
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<Customer> get(String uuid) async {
    try {
      final response = await _client.public.get<Map<String, dynamic>>(
        '/candidate/customers/$uuid',
      );
      return _parseCustomer(response.data!);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<Customer> create(Map<String, dynamic> payload) async {
    try {
      final response = await _client.public.post<Map<String, dynamic>>(
        '/candidate/customers',
        data: payload,
      );
      return _parseCustomer(response.data!);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<Customer> update(String uuid, Map<String, dynamic> payload) async {
    try {
      final response = await _client.public.put<Map<String, dynamic>>(
        '/candidate/customers/$uuid',
        data: payload,
      );
      return _parseCustomer(response.data!);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  static Customer _parseCustomer(Map<String, dynamic> body) =>
      ApiResponse.fromMap(
        body,
        (data) => Customer.fromMap(data! as Map<String, dynamic>),
      ).data;
}

final customersApiProvider = Provider<CustomersApi>(
  (ref) => CustomersApi(ref.watch(restClientProvider)),
);
