import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/users/users_api.dart';
import 'package:field_orders/modules/users/users_controller.dart';
import 'package:field_orders/shared/database/app_database.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/models/api_response.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockUsersApi extends Mock implements UsersApi {}

class MockConnectivityService extends Mock implements ConnectivityService {}

final _admin = User(
  uuid: 'user-1',
  name: 'Bia',
  email: 'bia@example.com',
  type: UserType.admin,
  createdAt: DateTime.utc(2026, 12, 2),
);

void main() {
  sqfliteFfiInit();

  late Database db;
  late MockUsersApi api;
  late MockConnectivityService connectivity;

  UsersController controller() {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        usersApiProvider.overrideWithValue(api),
        connectivityServiceProvider.overrideWithValue(connectivity),
      ],
    );
    addTearDown(container.dispose);
    return container.read(usersControllerProvider.notifier);
  }

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    addTearDown(db.close);
    api = MockUsersApi();
    connectivity = MockConnectivityService();
  });

  test('online grava a página no cache e offline lê o cache', () async {
    when(connectivity.isOnline).thenAnswer((_) async => true);
    when(() => api.list(page: 1)).thenAnswer(
      (_) async => ApiResponse(status: 200, message: 'OK', data: [_admin]),
    );

    final online = await controller().fetchPage(1);
    when(connectivity.isOnline).thenAnswer((_) async => false);
    final offline = await controller().fetchPage(1);

    expect(online.single.uuid, _admin.uuid);
    expect(offline.single.toMap(), _admin.toMap());
    verify(() => api.list(page: 1)).called(1);
  });

  test('offline sem cache devolve lista vazia sem chamar a API', () async {
    when(connectivity.isOnline).thenAnswer((_) async => false);

    expect(await controller().fetchPage(1), isEmpty);
    verifyNever(() => api.list(page: any(named: 'page')));
  });

  test('erro do servidor sobe para a tela', () async {
    when(connectivity.isOnline).thenAnswer((_) async => true);
    when(() => api.list(page: 1))
        .thenThrow(const ApiException(status: 500, message: 'Erro interno'));

    expect(controller().fetchPage(1), throwsA(isA<ApiException>()));
  });
}
