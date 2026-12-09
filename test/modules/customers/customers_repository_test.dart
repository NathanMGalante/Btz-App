import 'package:field_orders/modules/customers/customers_api.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/shared/database/app_database.dart';
import 'package:field_orders/shared/database/catalog_sync_queue_dao.dart';
import 'package:field_orders/shared/database/customers_dao.dart';
import 'package:field_orders/shared/models/catalog_operation.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockCustomersApi extends Mock implements CustomersApi {}

void main() {
  sqfliteFfiInit();

  const owner = 'user-1';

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

  Customer customer(String uuid, String document, {String? state}) => Customer(
    uuid: uuid,
    name: 'Cliente $uuid',
    document: document,
    state: state,
    createdAt: DateTime(2026, 12, 3),
  );

  Future<Customer> saveOffline(Customer customer, {required bool isNew}) async {
    final errors = await repository.save(
      customer,
      isNew: isNew,
      isOnline: false,
      ownerUserUuid: owner,
    );
    expect(errors, isNull);
    return (await repository.fetchPage(page: 1)).first;
  }

  test(
    'should save locally and enqueue as pending when creating offline',
    () async {
      final saved = await saveOffline(
        customer('new', '11.222.333/0001-81'),
        isNew: true,
      );

      expect(saved.syncStatus, SyncStatus.pending);
      expect(
        await CatalogSyncQueueDao(db)
            .has(saved.uuid, operation: CatalogOperation.create),
        isTrue,
      );
    },
  );

  test(
    'should update locally and enqueue when editing a synced customer offline',
    () async {
      await CustomersDao(db)
          .upsertAll([customer('c-1', '11.222.333/0001-81').toMap()]);

      final saved = await saveOffline(
        customer('c-1', '11.222.333/0001-81').copyWith(name: 'Editado'),
        isNew: false,
      );

      expect(saved.name, 'Editado');
      expect(saved.syncStatus, SyncStatus.pending);
      expect(
        await CatalogSyncQueueDao(db)
            .has('c-1', operation: CatalogOperation.update),
        isTrue,
      );
    },
  );

  test('should filter customers by state and document', () async {
    await CustomersDao(db).upsertAll([
      customer('c-1', '11.222.333/0001-81', state: 'SP').toMap(),
      customer('c-2', '45.723.174/0001-10', state: 'RJ').toMap(),
    ]);

    final byState = await repository.fetchPage(page: 1, state: 'rj');
    final byDocument = await repository.fetchPage(
      page: 1,
      document: '11222333000181',
    );

    expect(byState.map((customer) => customer.uuid), ['c-2']);
    expect(byDocument.map((customer) => customer.uuid), ['c-1']);
  });

  test(
    'should not return all customers when searching with malicious SQL',
    () async {
      await CustomersDao(db).upsertAll([
        for (final (uuid, document) in [
          ('c-1', '11.222.333/0001-81'),
          ('c-2', '45.723.174/0001-10'),
        ])
          customer(uuid, document).toMap(),
      ]);

      final found = await repository.fetchPage(page: 1, search: "' OR 1=1 --");

      expect(found, isEmpty);
      expect(await repository.fetchPage(page: 1), hasLength(2));
    },
  );
}
