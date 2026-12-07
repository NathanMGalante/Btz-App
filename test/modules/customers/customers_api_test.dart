import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/customers/customers_api.dart';
import 'package:field_orders/shared/network/rest_client.dart';

class MockRestClient extends Mock implements RestClient {}

void main() {
  /// Lista vazia com o [search] que chegou ao servidor (ou `null`).
  Future<Object?> sentSearch(String search) async {
    Object? sent;
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            sent = options.queryParameters['search'];
            handler.resolve(
              Response(
                requestOptions: options,
                data: {'status': 200, 'message': 'ok', 'data': <Object>[]},
              ),
            );
          },
        ),
      );
    final client = MockRestClient();
    when(() => client.public).thenReturn(dio);

    await CustomersApi(client).list(search: search);
    return sent;
  }

  test(
    'busca com 1 caractere não vai ao servidor (contrato exige 2)',
    () async {
      expect(await sentSearch(' a '), isNull);
    },
  );

  test('busca com 2 caracteres vai aparada ao servidor', () async {
    expect(await sentSearch(' ab '), 'ab');
  });
}
