import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/shared/network/rest_client.dart';
import 'package:field_orders/shared/storage/secure_storage_service.dart';

class MockSecureStorage extends Mock implements SecureStorageService {}

/// Responde 401 e roda [onFetch] enquanto a requisição está no servidor.
class _UnauthorizedAdapter implements HttpClientAdapter {
  _UnauthorizedAdapter(this.onFetch);

  final void Function() onFetch;
  Map<String, dynamic>? sentHeaders;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    sentHeaders = options.headers;
    onFetch();
    return ResponseBody.fromString(
      '{"message":"Unauthenticated."}',
      401,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late MockSecureStorage storage;
  String? token;

  /// Faz um GET autenticado que volta 401; [during] troca o token no meio.
  Future<int> invalidEventsFor({void Function()? during}) async {
    final client = RestClient(storage);
    addTearDown(client.dispose);
    client.private.httpClientAdapter = _UnauthorizedAdapter(during ?? () {});
    var events = 0;
    client.onSessionInvalid.listen((_) => events++);

    await expectLater(
      client.private.get<void>('/orders'),
      throwsA(isA<DioException>()),
    );
    await pumpEventQueue();
    return events;
  }

  setUp(() {
    storage = MockSecureStorage();
    token = 'token-a';
    when(() => storage.getToken()).thenAnswer((_) async => token);
  });

  test('401 com o token atual derruba a sessão', () async {
    expect(await invalidEventsFor(), 1);
  });

  test('401 de token antigo não derruba a sessão do novo usuário', () async {
    expect(await invalidEventsFor(during: () => token = 'token-b'), 0);
  });

  test('401 que chega depois do logout é ignorado', () async {
    expect(await invalidEventsFor(during: () => token = null), 0);
  });

  test('X-Api-Key vem da constante; vazia não vai no header', () async {
    Future<Map<String, dynamic>?> headersFor(String apiKey) async {
      final client = RestClient(storage, apiKey);
      addTearDown(client.dispose);
      final adapter = _UnauthorizedAdapter(() {});
      client.private.httpClientAdapter = adapter;
      await expectLater(
        client.private.get<void>('/orders'),
        throwsA(isA<DioException>()),
      );
      return adapter.sentHeaders;
    }

    final withKey = await headersFor('key');
    expect(withKey?['X-Api-Key'], 'key');
    expect(withKey?['Authorization'], 'Bearer token-a');
    expect(await headersFor(''), isNot(contains('X-Api-Key')));
  });
}
