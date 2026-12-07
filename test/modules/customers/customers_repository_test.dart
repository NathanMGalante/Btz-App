import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/customers/customers_api.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/shared/database/app_database.dart';
import 'package:field_orders/shared/database/catalog_sync_queue_dao.dart';
import 'package:field_orders/shared/database/customers_dao.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/models/catalog_operation.dart';
import 'package:field_orders/shared/models/local_uuid.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockCustomersApi extends Mock implements CustomersApi {}

void main() {
  sqfliteFfiInit();

  final customer = Customer(
    uuid: 'customer-1',
    name: 'Mercado Bom Preço Ltda',
    document: '11.222.333/0001-81',
    createdAt: DateTime(2026, 12, 3),
  );

  test('cadastro grava pendente com uuid local, enfileira e avisa', () async {
    final db = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    addTearDown(db.close);
    final api = MockCustomersApi();
    final repository = CustomersRepository(CustomersDao(db), api);
    addTearDown(repository.dispose);
    final changes = expectLater(repository.localChanges, emits(null));

    final uuid = await repository.create(customer, ownerUserUuid: 'user-1');

    await changes;
    expect(LocalUuid.isLocal(uuid), isTrue);
    final saved = (await repository.findByUuid(uuid))!;
    expect(saved.syncStatus, SyncStatus.pending);
    expect(saved.conflictReason, isNull);
    expect(
      await CatalogSyncQueueDao(db)
          .has(uuid, operation: CatalogOperation.create),
      isTrue,
    );
    verifyZeroInteractions(api);
  });

  test('uuid provisório trocado no sync acha o cliente pelo CNPJ', () async {
    final db = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    addTearDown(db.close);
    final dao = CustomersDao(db);
    final repository = CustomersRepository(dao, MockCustomersApi());
    addTearDown(repository.dispose);
    final tempUuid = await repository.create(customer, ownerUserUuid: 'user-1');
    final entry = (await CatalogSyncQueueDao(db).peek('user-1'))!;
    await dao.confirmCreate(
      ownerUserUuid: 'user-1',
      queueId: entry[CatalogSyncQueueTable.id]! as int,
      tempUuid: tempUuid,
      sentPayload: customer.toPayload(),
      serverRow: {...customer.toMap(), 'uuid': 'customer-server'},
    );

    final found = (await repository.findByUuid(
      tempUuid,
      document: customer.document,
    ))!;

    expect(found.uuid, 'customer-server');
    expect(found.syncStatus, SyncStatus.synced);
    expect(await repository.findByUuid(tempUuid), isNull);
  });

  group('save', () {
    late Database db;
    late MockCustomersApi api;
    late CustomersRepository repository;

    setUp(() async {
      db = await AppDatabase.open(
        factory: databaseFactoryFfiNoIsolate,
        path: inMemoryDatabasePath,
      );
      api = MockCustomersApi();
      repository = CustomersRepository(CustomersDao(db), api);
      await CustomersDao(db).upsertAll([customer.toMap()]);
    });
    tearDown(() async {
      repository.dispose();
      await db.close();
    });

    final other = Customer(
      uuid: '',
      name: 'Padaria Sol',
      document: '11.444.777/0001-61',
      createdAt: DateTime(2026, 12, 3),
    );

    test('online duplicado (409) devolve erro no campo e não grava', () async {
      when(() => api.create(other.toPayload())).thenThrow(
        const ApiException(
          status: 409,
          message: 'Já existe cliente com este document.',
        ),
      );

      final errors = await repository.save(
        other,
        isNew: true,
        isOnline: true,
        ownerUserUuid: 'user-1',
      );

      expect(errors, {'document': 'Já existe cliente com este CNPJ.'});
      expect(await repository.fetchPage(page: 1), hasLength(1));
      expect(await CatalogSyncQueueDao(db).peek('user-1'), isNull);
    });

    test('online ok grava o retorno como synced', () async {
      when(() => api.create(other.toPayload())).thenAnswer(
        (_) async =>
            Customer.fromMap({...other.toMap(), 'uuid': 'customer-server'}),
      );

      final errors = await repository.save(
        other,
        isNew: true,
        isOnline: true,
        ownerUserUuid: 'user-1',
      );

      expect(errors, isNull);
      final saved = (await repository.findByUuid('customer-server'))!;
      expect(saved.syncStatus, SyncStatus.synced);
      expect(await CatalogSyncQueueDao(db).peek('user-1'), isNull);
    });

    test('offline com CNPJ já no cache (sem máscara) devolve erro', () async {
      final errors = await repository.save(
        other.copyWith(document: '11222333000181'),
        isNew: true,
        isOnline: false,
        ownerUserUuid: 'user-1',
      );

      expect(errors, {
        'document': CustomersRepository.duplicateDocumentMessage,
      });
      expect(await CatalogSyncQueueDao(db).peek('user-1'), isNull);
      verifyZeroInteractions(api);
    });

    test('offline editando o próprio cliente não acusa duplicado', () async {
      final errors = await repository.save(
        customer.copyWith(name: 'Mercado Novo'),
        isNew: false,
        isOnline: false,
        ownerUserUuid: 'user-1',
      );

      expect(errors, isNull);
      expect(await CatalogSyncQueueDao(db).has(customer.uuid), isTrue);
    });
  });

  test('editar apagando o telefone manda null no PUT', () {
    final filled = Customer(
      uuid: 'customer-1',
      name: 'Mercado Bom Preço Ltda',
      document: '11.222.333/0001-81',
      city: 'São Paulo',
      state: 'SP',
      phone: '11987654321',
      createdAt: DateTime(2026, 12, 3),
    );

    final kept = filled.copyWith(name: 'Mercado Novo');
    final cleared = filled.copyWith(shouldClearPhone: true);

    expect(kept.toPayload()['phone'], '11987654321');
    expect(cleared.toPayload(), {
      'name': 'Mercado Bom Preço Ltda',
      'document': '11.222.333/0001-81',
      'city': 'São Paulo',
      'state': 'SP',
      'phone': null,
    });
  });
}
