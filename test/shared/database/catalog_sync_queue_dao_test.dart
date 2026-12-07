import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:field_orders/shared/database/app_database.dart';
import 'package:field_orders/shared/database/catalog_sync_queue_dao.dart';
import 'package:field_orders/shared/database/customers_dao.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/database/orders_dao.dart';
import 'package:field_orders/shared/database/products_dao.dart';
import 'package:field_orders/shared/database/settings_dao.dart';
import 'package:field_orders/shared/database/sync_queue_dao.dart';
import 'package:field_orders/shared/database/users_dao.dart';
import 'package:field_orders/shared/models/catalog_entity.dart';
import 'package:field_orders/shared/models/catalog_operation.dart';
import 'package:field_orders/shared/models/local_uuid.dart';
import 'package:field_orders/shared/models/sync_operation.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _owner = 'user-1';
const _otherOwner = 'user-2';

Map<String, Object?> _customer({
  String? uuid,
  String name = 'Mercado Bom Preço',
}) => {
  CustomersTable.uuid: ?uuid,
  CustomersTable.customerName: name,
  CustomersTable.document: '11222333000181',
  CustomersTable.createdAt: '2026-12-01T00:00:00.000Z',
};

Map<String, Object?> _product({
  String? uuid,
  String name = 'Café Torrado 500g',
}) => {
  ProductsTable.uuid: ?uuid,
  ProductsTable.sku: 'CAF-500',
  ProductsTable.productName: name,
  ProductsTable.unit: 'un',
  ProductsTable.price: '18.90',
  ProductsTable.active: 1,
  ProductsTable.createdAt: '2026-12-01T00:00:00.000Z',
};

Future<List<Map<String, Object?>>> _schema(Database db) => db.rawQuery(
  'SELECT type, name, tbl_name, sql FROM sqlite_master '
  "WHERE name NOT LIKE 'sqlite_%' ORDER BY name",
);

void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfiNoIsolate;

  group('migrations do catálogo', () {
    late Directory dir;

    setUp(() => dir = Directory.systemTemp.createTempSync('pedidos_db_'));
    tearDown(() => dir.deleteSync(recursive: true));

    Future<Database> openAt(String path, int version) => factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: version,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) => AppDatabase.migrate(db, 0, version),
      ),
    );

    test('v3 → v4 preserva clientes e produtos como synced', () async {
      final path = join(dir.path, AppDatabase.fileName);
      final v3 = await openAt(path, 3);
      await v3.insert(CustomersTable.name, _customer(uuid: 'c-1'));
      await v3.insert(ProductsTable.name, _product(uuid: 'p-1'));
      await v3.close();

      final db = await AppDatabase.open(factory: factory, path: path);
      addTearDown(db.close);

      expect(await db.getVersion(), AppDatabase.currentVersion);
      final customer = (await CustomersDao(db).findByUuid('c-1'))!;
      expect(customer[CustomersTable.syncStatus], SyncStatus.synced.name);
      expect(customer[CustomersTable.conflictReason], isNull);
      final product = (await ProductsDao(db).fetchByUuids({'p-1'})).single;
      expect(product[ProductsTable.syncStatus], SyncStatus.synced.name);
      expect(await CatalogSyncQueueDao(db).countPending(_owner), 0);
      expect(await UsersDao(db).fetchPage(limit: 10, offset: 0), isEmpty);
    });

    test('v4 → v5 preserva recusa e fila; snapshot nasce nulo', () async {
      final path = join(dir.path, AppDatabase.fileName);
      final v4 = await openAt(path, 4);
      await v4.insert(CustomersTable.name, {
        ..._customer(uuid: 'c-1'),
        CustomersTable.syncStatus: SyncStatus.conflict.name,
        CustomersTable.conflictReason: 'Documento já cadastrado',
      });
      await v4.insert(ProductsTable.name, _product(uuid: 'p-1'));
      await CatalogSyncQueueDao(v4).enqueue(
        ownerUserUuid: _owner,
        entity: CatalogEntity.customer,
        entityUuid: 'c-1',
        operation: CatalogOperation.update,
        payload: {'name': 'Mercado Bom Preço'},
      );
      await v4.close();

      final db = await AppDatabase.open(factory: factory, path: path);
      addTearDown(db.close);

      expect(await db.getVersion(), 5);
      final customer = (await CustomersDao(db).findByUuid('c-1'))!;
      expect(customer[CustomersTable.syncStatus], SyncStatus.conflict.name);
      expect(
        customer[CustomersTable.conflictReason],
        'Documento já cadastrado',
      );
      expect(customer[CustomersTable.serverSnapshot], isNull);
      final product = (await ProductsDao(db).fetchByUuids({'p-1'})).single;
      expect(product[ProductsTable.syncStatus], SyncStatus.synced.name);
      expect(product[ProductsTable.serverSnapshot], isNull);
      expect(await CatalogSyncQueueDao(db).countPending(_owner), 1);
    });

    test('instalação nova tem o mesmo schema que v1 → atual', () async {
      final upgradedPath = join(dir.path, 'upgraded.db');
      await (await openAt(upgradedPath, 1)).close();
      final upgraded = await AppDatabase.open(
        factory: factory,
        path: upgradedPath,
      );
      addTearDown(upgraded.close);
      final fresh = await AppDatabase.open(
        factory: factory,
        path: join(dir.path, 'fresh.db'),
      );
      addTearDown(fresh.close);

      final schema = await _schema(fresh);
      expect(
        schema.map((row) => row['name']),
        containsAll([
          'catalog_sync_queue',
          'idx_catalog_sync_queue_owner',
          'users',
          'idx_users_created',
        ]),
      );
      expect(await _schema(upgraded), schema);
    });
  });

  group('cache de usuários', () {
    late Database db;
    late UsersDao users;

    setUp(() async {
      db = await AppDatabase.open(factory: factory, path: inMemoryDatabasePath);
      users = UsersDao(db);
    });
    tearDown(() => db.close());

    Map<String, Object?> user(String uuid, String name, String createdAt) => {
      UsersTable.uuid: uuid,
      UsersTable.userName: name,
      UsersTable.email: '$uuid@example.com',
      UsersTable.type: 'seller',
      UsersTable.createdAt: createdAt,
    };

    Future<List<Object?>> uuids({int limit = 10, int offset = 0}) async =>
        (await users.fetchPage(
          limit: limit,
          offset: offset,
        )).map((u) => u[UsersTable.uuid]).toList();

    test('mais novos primeiro, uuid desempata, paginado', () async {
      await users.upsertAll([
        user('u-1', 'Bia', '2026-12-01T10:00:00.000Z'),
        user('u-3', 'Caio', '2026-12-02T10:00:00.000Z'),
        user('u-2', 'Dani', '2026-12-02T10:00:00.000Z'),
      ]);

      expect(await uuids(), ['u-2', 'u-3', 'u-1']);
      expect(
        [...await uuids(limit: 2), ...await uuids(limit: 2, offset: 2)],
        ['u-2', 'u-3', 'u-1'],
      );
    });

    test('upsert substitui a linha do servidor', () async {
      await users.upsertAll([user('u-1', 'Bia', '2026-12-01T10:00:00.000Z')]);
      await users.upsertAll([
        user('u-1', 'Bia Admin', '2026-12-01T10:00:00.000Z')
          ..[UsersTable.type] = 'admin',
      ]);

      final row = (await users.fetchPage(limit: 10, offset: 0)).single;
      expect(row[UsersTable.userName], 'Bia Admin');
      expect(row[UsersTable.type], 'admin');
      await expectLater(
        users.upsertAll([
          user('u-2', 'Caio', '2026-12-01T10:00:00.000Z')
            ..[UsersTable.type] = 'owner',
        ]),
        throwsA(isA<DatabaseException>()),
      );
    });
  });

  group('catálogo offline', () {
    late Database db;
    late CustomersDao customers;
    late ProductsDao products;
    late CatalogSyncQueueDao queue;

    setUp(() async {
      db = await AppDatabase.open(factory: factory, path: inMemoryDatabasePath);
      customers = CustomersDao(db);
      products = ProductsDao(db);
      queue = CatalogSyncQueueDao(db);
    });
    tearDown(() => db.close());

    Future<String> createCustomer({String owner = _owner}) =>
        customers.saveLocal(
          ownerUserUuid: owner,
          row: _customer(),
          operation: CatalogOperation.create,
          payload: {'name': 'Mercado Bom Preço'},
        );

    Future<String> createProduct({String owner = _owner}) => products.saveLocal(
      ownerUserUuid: owner,
      row: _product(),
      operation: CatalogOperation.create,
      payload: {'name': 'Café Torrado 500g'},
    );

    Future<int> count(String table) async =>
        (await db.rawQuery('SELECT COUNT(*) AS total FROM $table'))
                .first['total']!
            as int;

    test('create offline ganha uuid local e entra na fila', () async {
      final uuid = await createCustomer();

      expect(LocalUuid.isLocal(uuid), isTrue);
      expect(await createCustomer(), isNot(uuid));
      final row = (await customers.findByUuid(uuid))!;
      expect(row[CustomersTable.syncStatus], SyncStatus.pending.name);
      final entry = (await queue.peek(_owner))!;
      expect(entry[CatalogSyncQueueTable.entity], CatalogEntity.customer.name);
      expect(entry[CatalogSyncQueueTable.entityUuid], uuid);
      expect(entry[CatalogSyncQueueTable.operation], 'create');
      expect(entry[CatalogSyncQueueTable.payload], {
        'name': 'Mercado Bom Preço',
      });
      await expectLater(
        customers.saveLocal(
          ownerUserUuid: _owner,
          row: _customer(uuid: 'missing'),
          operation: CatalogOperation.update,
          payload: const {},
        ),
        throwsStateError,
      );
    });

    test('edição antes do envio troca o payload do create', () async {
      final uuid = await createCustomer();
      await customers.saveLocal(
        ownerUserUuid: _owner,
        row: _customer(uuid: uuid, name: 'Mercado Novo'),
        operation: CatalogOperation.update,
        payload: {'name': 'Mercado Novo'},
      );

      expect(await queue.countPending(_owner), 1);
      final entry = (await queue.peek(_owner))!;
      expect(entry[CatalogSyncQueueTable.operation], 'create');
      expect(entry[CatalogSyncQueueTable.payload], {'name': 'Mercado Novo'});
    });

    test('confirmCreate troca o uuid local em todas as referências', () async {
      final customerUuid = await createCustomer();
      final productUuid = await createProduct();
      final settings = SettingsDao(db);
      await settings.write(_owner, SettingsKeys.lastCustomerUuid, customerUuid);
      final orderId = await OrdersDao(db).saveLocal(
        ownerUserUuid: _owner,
        order: {
          OrdersTable.status: 'draft',
          OrdersTable.customerUuid: customerUuid,
          OrdersTable.customerName: 'Mercado Bom Preço',
          OrdersTable.total: '18.90',
          OrdersTable.createdAt: '2026-12-04T13:00:00.000Z',
          OrdersTable.updatedAt: '2026-12-04T13:00:00.000Z',
        },
        items: [
          {
            OrderItemsTable.productUuid: productUuid,
            OrderItemsTable.productName: 'Café Torrado 500g',
            OrderItemsTable.quantity: 1,
            OrderItemsTable.unitPrice: '18.90',
            OrderItemsTable.position: 1,
          },
        ],
        operation: SyncOperation.create,
        payload: {
          'customer_uuid': customerUuid,
          'items': [
            {'product_uuid': productUuid},
          ],
        },
      );

      final customerEntry = (await queue.peek(_owner))!;
      await customers.confirmCreate(
        ownerUserUuid: _owner,
        queueId: customerEntry[CatalogSyncQueueTable.id]! as int,
        tempUuid: customerUuid,
        sentPayload: {'name': 'Mercado Bom Preço'},
        serverRow: _customer(uuid: 'c-server'),
      );
      final productEntry = (await queue.peek(_owner))!;
      await products.confirmCreate(
        ownerUserUuid: _owner,
        queueId: productEntry[CatalogSyncQueueTable.id]! as int,
        tempUuid: productUuid,
        sentPayload: {'name': 'Café Torrado 500g'},
        serverRow: _product(uuid: 'p-server'),
      );

      expect(await customers.findByUuid(customerUuid), isNull);
      final customer = (await customers.findByUuid('c-server'))!;
      expect(customer[CustomersTable.syncStatus], SyncStatus.synced.name);
      final product = (await products.fetchByUuids({'p-server'})).single;
      expect(product[ProductsTable.syncStatus], SyncStatus.synced.name);
      expect(await products.fetchByUuids({productUuid}), isEmpty);
      expect(await queue.countPending(_owner), 0);
      final order = (await OrdersDao(db)
          .findByLocalId(orderId, ownerUserUuid: _owner))!;
      expect(order[OrdersTable.customerUuid], 'c-server');
      expect(
        (await OrdersDao(db).fetchItems(orderId))
            .single[OrderItemsTable.productUuid],
        'p-server',
      );
      expect((await SyncQueueDao(db).peek(_owner))![SyncQueueTable.payload], {
        'customer_uuid': 'c-server',
        'items': [
          {'product_uuid': 'p-server'},
        ],
      });
      expect(
        await settings.read(_owner, SettingsKeys.lastCustomerUuid),
        'c-server',
      );
    });

    test('edição durante o POST vira update com o uuid do servidor', () async {
      final uuid = await createCustomer();
      final entry = (await queue.peek(_owner))!;
      await customers.saveLocal(
        ownerUserUuid: _owner,
        row: _customer(uuid: uuid, name: 'Mercado Novo'),
        operation: CatalogOperation.update,
        payload: {'name': 'Mercado Novo'},
      );
      // Refresh durante o POST já trouxe o cliente criado.
      await customers.upsertAll([_customer(uuid: 'c-server')]);

      await customers.confirmCreate(
        ownerUserUuid: _owner,
        queueId: entry[CatalogSyncQueueTable.id]! as int,
        tempUuid: uuid,
        sentPayload: {'name': 'Mercado Bom Preço'},
        serverRow: _customer(uuid: 'c-server'),
      );

      expect(await count(CustomersTable.name), 1);
      final row = (await customers.findByUuid('c-server'))!;
      expect(row[CustomersTable.customerName], 'Mercado Novo');
      expect(row[CustomersTable.syncStatus], SyncStatus.pending.name);
      final next = (await queue.peek(_owner))!;
      expect(next[CatalogSyncQueueTable.operation], 'update');
      expect(next[CatalogSyncQueueTable.entityUuid], 'c-server');

      await customers.confirmSync(
        queueId: next[CatalogSyncQueueTable.id]! as int,
        uuid: 'c-server',
        sentPayload: {'name': 'Mercado Novo'},
        serverRow: _customer(uuid: 'c-server', name: 'Mercado Novo'),
      );
      expect(
        (await customers.findByUuid('c-server'))![CustomersTable.syncStatus],
        SyncStatus.synced.name,
      );
      expect(await queue.peek(_owner), isNull);
    });

    test('upsert do servidor não pisa em pending nem em conflict', () async {
      await customers.upsertAll([
        _customer(uuid: 'c-1'),
        _customer(uuid: 'c-2'),
      ]);
      await customers.saveLocal(
        ownerUserUuid: _owner,
        row: _customer(uuid: 'c-1', name: 'Local'),
        operation: CatalogOperation.update,
        payload: {'name': 'Local'},
      );
      await customers.saveLocal(
        ownerUserUuid: _owner,
        row: _customer(uuid: 'c-2', name: 'Recusado'),
        operation: CatalogOperation.update,
        payload: {'name': 'Recusado'},
      );
      await customers.markConflict(
        'c-2',
        null,
        reason: 'Documento já cadastrado',
      );

      await customers.upsertAll([
        _customer(uuid: 'c-1', name: 'Servidor'),
        _customer(uuid: 'c-2', name: 'Servidor'),
        _customer(uuid: 'c-3', name: 'Novo'),
      ]);

      expect(
        (await customers.findByUuid('c-1'))![CustomersTable.customerName],
        'Local',
      );
      final rejected = (await customers.findByUuid('c-2'))!;
      expect(rejected[CustomersTable.customerName], 'Recusado');
      expect(rejected[CustomersTable.syncStatus], SyncStatus.conflict.name);
      expect(
        rejected[CustomersTable.conflictReason],
        'Documento já cadastrado',
      );
      expect(
        (await customers.findByUuid('c-3'))![CustomersTable.customerName],
        'Novo',
      );
      await customers.upsertAll([_customer(uuid: 'c-3', name: 'Atualizado')]);
      expect(
        (await customers.findByUuid('c-3'))![CustomersTable.customerName],
        'Atualizado',
      );
    });

    test(
      'markConflict grava o snapshot; edição e confirmação limpam',
      () async {
        await customers.upsertAll([_customer(uuid: 'c-1')]);
        await customers.saveLocal(
          ownerUserUuid: _owner,
          row: _customer(uuid: 'c-1', name: 'Local'),
          operation: CatalogOperation.update,
          payload: {'name': 'Local'},
        );

        expect(
          await customers.markConflict('c-1', {
            'uuid': 'c-9',
            'name': "' OR 1=1 --",
          }, reason: 'Documento já cadastrado'),
          1,
        );
        expect(await customers.markConflict('missing', const {}), 0);
        var row = (await customers.findByUuid('c-1'))!;
        expect(row[CustomersTable.syncStatus], SyncStatus.conflict.name);
        expect(row[CustomersTable.conflictReason], 'Documento já cadastrado');
        expect(jsonDecode(row[CustomersTable.serverSnapshot]! as String), {
          'uuid': 'c-9',
          'name': "' OR 1=1 --",
        });
        // Refresh não pisa no conflito nem no snapshot.
        await customers.upsertAll([_customer(uuid: 'c-1', name: 'Servidor')]);
        expect(
          (await customers.findByUuid('c-1'))![CustomersTable.serverSnapshot],
          isNotNull,
        );

        await customers.saveLocal(
          ownerUserUuid: _owner,
          row: _customer(uuid: 'c-1', name: 'Corrigido'),
          operation: CatalogOperation.update,
          payload: {'name': 'Corrigido'},
        );
        row = (await customers.findByUuid('c-1'))!;
        expect(row[CustomersTable.syncStatus], SyncStatus.pending.name);
        expect(row[CustomersTable.serverSnapshot], isNull);
        expect(row[CustomersTable.conflictReason], isNull);

        final entry = (await queue.peek(_owner))!;
        await customers.markConflict('c-1', {'uuid': 'c-9'});
        expect(await queue.peek(_owner), isNull);
        await customers.confirmSync(
          queueId: entry[CatalogSyncQueueTable.id]! as int,
          uuid: 'c-1',
          sentPayload: {'name': 'Corrigido'},
          serverRow: _customer(uuid: 'c-1', name: 'Corrigido'),
        );
        row = (await customers.findByUuid('c-1'))!;
        expect(row[CustomersTable.syncStatus], SyncStatus.synced.name);
        expect(row[CustomersTable.serverSnapshot], isNull);

        // Recusa 422 sem snapshot apaga o de um conflito anterior.
        await products.upsertAll([_product(uuid: 'p-1')]);
        await products.markConflict('p-1', {'uuid': 'p-9'}, reason: 'SKU');
        await products.markConflict('p-1', null, reason: 'Produto em uso');
        final product = (await products.fetchByUuids({'p-1'})).single;
        expect(product[ProductsTable.serverSnapshot], isNull);
        expect(product[ProductsTable.conflictReason], 'Produto em uso');
      },
    );

    test('fila FIFO, pula recusados e skip, isolada por dono', () async {
      final first = await createCustomer();
      final second = await createProduct();
      final third = await createCustomer();
      await createCustomer(owner: _otherOwner);

      Future<Object?> head({Set<String> skip = const {}}) async =>
          (await queue.peek(
            _owner,
            skipEntityUuids: skip,
          ))?[CatalogSyncQueueTable.entityUuid];

      expect(await head(), first);
      expect(await head(skip: {first}), second);
      await customers.markConflict(
        first,
        null,
        reason: 'Documento já cadastrado',
      );
      expect(await head(), second);
      expect(await head(skip: {second}), third);
      expect(await queue.countPending(_owner), 3);
      expect(await queue.countPending(_otherOwner), 1);
      // Em Erro não conta como aguardando envio: vai para "atenção".
      expect(await queue.countPending(_owner, status: SyncStatus.pending), 2);
      expect(await queue.countPending(_owner, status: SyncStatus.conflict), 1);
      expect(
        await queue.countPending(_otherOwner, status: SyncStatus.conflict),
        0,
      );
      expect(await queue.peek("' OR 1=1 --"), isNull);
      expect(await queue.countPending("' OR 1=1 --"), 0);
      expect(await head(skip: {"' OR 1=1 --"}), second);

      // Nova edição tira a recusa e o item volta para a fila.
      await customers.saveLocal(
        ownerUserUuid: _owner,
        row: _customer(uuid: first, name: 'Corrigido'),
        operation: CatalogOperation.update,
        payload: {'name': 'Corrigido'},
      );
      expect(await head(), first);
      final row = (await customers.findByUuid(first))!;
      expect(row[CustomersTable.syncStatus], SyncStatus.pending.name);
      expect(row[CustomersTable.conflictReason], isNull);
    });

    test('excluir produto só local apaga linha e fila', () async {
      final uuid = await createProduct();

      await products.deleteLocal(ownerUserUuid: _owner, uuid: uuid);

      expect(await count(ProductsTable.name), 0);
      expect(await queue.countPending(_owner), 0);
    });

    test(
      'excluir produto do servidor enfileira delete e some da lista',
      () async {
        await products.upsertAll([_product(uuid: 'p-1')]);
        await products.saveLocal(
          ownerUserUuid: _owner,
          row: _product(uuid: 'p-1', name: 'Editado'),
          operation: CatalogOperation.update,
          payload: {'name': 'Editado'},
        );

        await products.deleteLocal(ownerUserUuid: _owner, uuid: 'p-1');

        expect(await products.fetchPage(limit: 10, offset: 0), isEmpty);
        expect(await queue.countPending(_owner), 1);
        final entry = (await queue.peek(_owner))!;
        expect(entry[CatalogSyncQueueTable.operation], 'delete');

        // Recusada, a exclusão volta a aparecer.
        await products.markConflict('p-1', null, reason: 'Produto em uso');
        expect(await products.fetchPage(limit: 10, offset: 0), hasLength(1));

        await products.confirmDelete(
          queueId: entry[CatalogSyncQueueTable.id]! as int,
          uuid: 'p-1',
        );
        expect(await count(ProductsTable.name), 0);
        expect(await queue.countPending(_owner), 0);
      },
    );

    test('produto excluído durante o POST: delete vai para a fila', () async {
      final uuid = await createProduct();
      final entry = (await queue.peek(_owner))!;
      await products.deleteLocal(ownerUserUuid: _owner, uuid: uuid);

      await products.confirmCreate(
        ownerUserUuid: _owner,
        queueId: entry[CatalogSyncQueueTable.id]! as int,
        tempUuid: uuid,
        sentPayload: {'name': 'Café Torrado 500g'},
        serverRow: _product(uuid: 'p-server'),
      );

      expect(await count(ProductsTable.name), 0);
      final next = (await queue.peek(_owner))!;
      expect(next[CatalogSyncQueueTable.operation], 'delete');
      expect(next[CatalogSyncQueueTable.entityUuid], 'p-server');
    });

    test(
      'deleteOwnerData tira só a fila do dono e o que ela alterou',
      () async {
        await customers.upsertAll([
          _customer(uuid: 'c-synced'),
          _customer(uuid: 'c-edited'),
        ]);
        await customers.saveLocal(
          ownerUserUuid: _owner,
          row: _customer(uuid: 'c-edited', name: 'Local'),
          operation: CatalogOperation.update,
          payload: {'name': 'Local'},
        );
        await createCustomer();
        await createProduct();
        final others = await createCustomer(owner: _otherOwner);

        await OrdersDao(db).deleteOwnerData("' OR 1=1 --");
        expect(await queue.countPending(_owner), 3);

        await OrdersDao(db).deleteOwnerData(_owner);

        expect(await queue.countPending(_owner), 0);
        expect(await queue.countPending(_otherOwner), 1);
        expect(await customers.findByUuid('c-synced'), isNotNull);
        expect(await customers.findByUuid('c-edited'), isNull);
        expect(await customers.findByUuid(others), isNotNull);
        expect(await count(CustomersTable.name), 2);
        expect(await count(ProductsTable.name), 0);
      },
    );
  });
}
