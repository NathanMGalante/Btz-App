import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/models/product_unit.dart';
import 'package:field_orders/modules/products/products_api.dart';
import 'package:field_orders/modules/products/products_repository.dart';
import 'package:field_orders/shared/database/app_database.dart';
import 'package:field_orders/shared/database/catalog_sync_queue_dao.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/database/products_dao.dart';
import 'package:field_orders/shared/models/catalog_operation.dart';
import 'package:field_orders/shared/models/local_uuid.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockProductsApi extends Mock implements ProductsApi {}

void main() {
  sqfliteFfiInit();

  const owner = 'user-1';
  final coffee = Product(
    uuid: 'product-1',
    sku: 'CAF-500',
    name: 'Café Torrado 500g',
    unit: ProductUnit.un,
    price: 18.90,
    isActive: true,
    createdAt: DateTime.utc(2026, 12, 3),
  );

  late Database db;
  late CatalogSyncQueueDao queue;
  late MockProductsApi api;
  late ProductsRepository repository;

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    final dao = ProductsDao(db);
    queue = CatalogSyncQueueDao(db);
    api = MockProductsApi();
    repository = ProductsRepository(dao, api);
    await dao.upsertAll([coffee.toRow()]);
  });
  tearDown(() async {
    repository.dispose();
    await db.close();
  });

  test('uuid provisório trocado no sync acha o produto pelo sku', () async {
    final created = coffee.copyWith(sku: 'CAF-1KG', name: 'Café 1 kg');
    final tempUuid = await repository.create(created, ownerUserUuid: owner);
    final entry = (await queue.peek(owner))!;
    await ProductsDao(db).confirmCreate(
      ownerUserUuid: owner,
      queueId: entry[CatalogSyncQueueTable.id]! as int,
      tempUuid: tempUuid,
      sentPayload: created.toPayload(),
      serverRow: {...created.toRow(), 'uuid': 'product-server'},
    );

    final found = (await repository.findByUuid(tempUuid, sku: 'CAF-1KG'))!;

    expect(found.uuid, 'product-server');
    expect(found.syncStatus, SyncStatus.synced);
    expect(await repository.findByUuid(tempUuid), isNull);
  });

  test('criar grava pendente com uuid local, enfileira e avisa', () async {
    final changes = expectLater(repository.localChanges, emits(null));

    final uuid = await repository.create(
      coffee.copyWith(sku: 'CAF-1KG', name: 'Café 1 kg'),
      ownerUserUuid: owner,
    );

    await changes;
    expect(LocalUuid.isLocal(uuid), isTrue);
    final saved = (await repository.findByUuids({uuid}))[uuid]!;
    expect(saved.syncStatus, SyncStatus.pending);
    expect(saved.name, 'Café 1 kg');
    expect(await queue.has(uuid, operation: CatalogOperation.create), isTrue);
    verifyZeroInteractions(api);
  });

  test('editar grava pendente e enfileira o PUT, sem chamar a API', () async {
    await repository.update(coffee.copyWith(price: 20), ownerUserUuid: owner);

    final saved = (await repository.findByUuids({coffee.uuid}))[coffee.uuid]!;
    expect(saved.price, 20);
    expect(saved.syncStatus, SyncStatus.pending);
    expect(
      await queue.has(coffee.uuid, operation: CatalogOperation.update),
      isTrue,
    );
    verifyZeroInteractions(api);
  });

  test('excluir do servidor some da lista e põe o DELETE na fila', () async {
    await repository.delete(coffee.uuid, ownerUserUuid: owner);

    expect(await repository.fetchPage(page: 1), isEmpty);
    expect(
      await queue.has(coffee.uuid, operation: CatalogOperation.delete),
      isTrue,
    );
    verifyZeroInteractions(api);
  });

  group('save', () {
    // Novo: uuid vazio, como o formulário manda.
    final tea = Product(
      uuid: '',
      sku: 'CHA-100',
      name: 'Chá 100g',
      unit: ProductUnit.un,
      price: 9.5,
      isActive: true,
      createdAt: DateTime.utc(2026, 12, 3),
    );

    test('online recusado (422) devolve erro no campo e não grava', () async {
      when(() => api.create(tea.toPayload())).thenThrow(
        const ApiException(
          status: 422,
          message: 'Dados inválidos.',
          errors: {
            'sku': ['O campo sku já está sendo utilizado.'],
          },
        ),
      );

      final errors = await repository.save(
        tea,
        isNew: true,
        isOnline: true,
        ownerUserUuid: owner,
      );

      expect(errors, {'sku': 'O campo SKU já está sendo utilizado.'});
      expect(await ProductsDao(db).findBySku('CHA-100'), isNull);
      expect(await queue.peek(owner), isNull);
    });

    test('online ok grava o retorno como synced, sem fila', () async {
      when(() => api.create(tea.toPayload())).thenAnswer(
        (_) async => Product.fromRow({
          ...tea.toRow(),
          ProductsTable.uuid: 'product-server',
        }),
      );

      final errors = await repository.save(
        tea,
        isNew: true,
        isOnline: true,
        ownerUserUuid: owner,
      );

      expect(errors, isNull);
      final saved = (await repository.findByUuid('product-server'))!;
      expect(saved.syncStatus, SyncStatus.synced);
      expect(await queue.peek(owner), isNull);
    });

    test('rede cai na chamada: grava pendente na fila', () async {
      when(() => api.create(tea.toPayload()))
          .thenThrow(const ApiException(status: null, message: 'Sem conexão.'));

      final errors = await repository.save(
        tea,
        isNew: true,
        isOnline: true,
        ownerUserUuid: owner,
      );

      expect(errors, isNull);
      final entry = (await queue.peek(owner))!;
      expect(entry[CatalogSyncQueueTable.operation], 'create');
    });

    test('offline com SKU já no cache devolve erro e não grava', () async {
      final errors = await repository.save(
        tea.copyWith(sku: coffee.sku),
        isNew: true,
        isOnline: false,
        ownerUserUuid: owner,
      );

      expect(errors, {'sku': ProductsRepository.duplicateSkuMessage});
      expect(await queue.peek(owner), isNull);
      verifyZeroInteractions(api);
    });

    test('offline editando o próprio produto não acusa duplicado', () async {
      final errors = await repository.save(
        coffee.copyWith(price: 20),
        isNew: false,
        isOnline: false,
        ownerUserUuid: owner,
      );

      expect(errors, isNull);
      expect(await queue.has(coffee.uuid), isTrue);
    });
  });

  test('excluir criado offline apaga local e a fila, sem envio', () async {
    final uuid = await repository.create(
      coffee.copyWith(sku: 'CAF-1KG'),
      ownerUserUuid: owner,
    );

    await repository.delete(uuid, ownerUserUuid: owner);

    expect(await repository.findByUuids({uuid}), isEmpty);
    expect(await queue.has(uuid), isFalse);
  });
}
