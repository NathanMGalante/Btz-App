import 'dart:async';

import 'package:dio/dio.dart';
import 'package:field_orders/shared/network/rest_client.dart';
import 'package:field_orders/shared/storage/secure_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockSecureStorage extends Mock implements SecureStorageService {}

class _UnauthorizedAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '{}',
    401,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

void main() {
  late RestClient client;
  late List<void> events;

  setUp(() {
    client = RestClient(MockSecureStorage(), 'key');
    client.public.httpClientAdapter = _UnauthorizedAdapter();
    events = [];
    final subscription = client.onSessionInvalid.listen(events.add);
    addTearDown(() async {
      await subscription.cancel();
      await client.dispose();
    });
  });

  test('should invalidate the session on 401 from a public route', () async {
    await expectLater(
      client.public.get('/customers'),
      throwsA(isA<DioException>()),
    );
    await Future<void>.delayed(Duration.zero);

    expect(events, hasLength(1));
  });

  test('should not invalidate the session on 401 from login', () async {
    await expectLater(
      client.public.post('/auth/login'),
      throwsA(isA<DioException>()),
    );
    await Future<void>.delayed(Duration.zero);

    expect(events, isEmpty);
  });
}
