import 'package:field_orders/modules/customers/customers_api.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/shared/database/app_database.dart';
import 'package:field_orders/shared/database/customers_dao.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockCustomersApi extends Mock implements CustomersApi {}

void main() {
  sqfliteFfiInit();

  late Database db;
  late CustomersRepository repository;

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    repository = CustomersRepository(CustomersDao(db), MockCustomersApi());
  });
  tearDown(() => db.close());

  test(
    'should not return all customers when searching with malicious SQL',
    () async {
      await CustomersDao(db).upsertAll([
        for (final (uuid, document) in [
          ('c-1', '11.222.333/0001-81'),
          ('c-2', '45.723.174/0001-10'),
        ])
          Customer(
            uuid: uuid,
            name: 'Cliente $uuid',
            document: document,
            createdAt: DateTime(2026, 12, 3),
          ).toMap(),
      ]);

      final found = await repository.fetchPage(page: 1, search: "' OR 1=1 --");

      expect(found, isEmpty);
      expect(await repository.fetchPage(page: 1), hasLength(2));
    },
  );
}
