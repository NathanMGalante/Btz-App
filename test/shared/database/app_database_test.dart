import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:field_orders/shared/database/app_database.dart';
import 'package:field_orders/shared/database/customers_dao.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/database/orders_dao.dart';
import 'package:field_orders/shared/database/products_dao.dart';
import 'package:field_orders/shared/database/settings_dao.dart';
import 'package:field_orders/shared/database/sync_queue_dao.dart';
import 'package:field_orders/shared/models/sync_operation.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _owner = 'user-1';
const _otherOwner = 'user-2';

Map<String, Object?> _order({
  String? serverUuid,
  String customerName = 'Mercado Bom Preço Ltda',
  String createdAt = '2026-12-04T13:00:00.000Z',
  String notes = '',
  String status = 'draft',
}) => {
  OrdersTable.serverUuid: serverUuid,
  OrdersTable.status: status,
  OrdersTable.customerUuid: 'customer-1',
  OrdersTable.customerName: customerName,
  OrdersTable.customerDocument: '11.222.333/0001-81',
  OrdersTable.notes: notes,
  OrdersTable.total: '37.80',
  OrdersTable.createdAt: createdAt,
  OrdersTable.updatedAt: createdAt,
};

Map<String, Object?> _item({int quantity = 2, int position = 1}) => {
  OrderItemsTable.productUuid: 'product-1',
  OrderItemsTable.productName: 'Café Torrado 500g',
  OrderItemsTable.quantity: quantity,
  OrderItemsTable.unitPrice: '18.90',
  OrderItemsTable.position: position,
};

void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfiNoIsolate;

  group('migrations', () {
    late Directory dir;

    setUp(() => dir = Directory.systemTemp.createTempSync('pedidos_db_'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('v1 → v3 preserva pedidos, itens e fila', () async {
      final path = join(dir.path, AppDatabase.fileName);
      final v1 = await factory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
          onCreate: (db, version) => AppDatabase.migrate(db, 0, version),
        ),
      );
      final localId = await v1.insert(OrdersTable.name, {
        ..._order(serverUuid: 'order-1'),
        OrdersTable.ownerUserUuid: _owner,
        OrdersTable.version: 1,
        OrdersTable.syncStatus: SyncStatus.pending.name,
      });
      await v1.insert(OrderItemsTable.name, {
        ..._item(),
        OrderItemsTable.orderLocalId: localId,
      });
      await SyncQueueDao(v1).enqueue(
        ownerUserUuid: _owner,
        orderLocalId: localId,
        operation: SyncOperation.update,
        payload: {'version': 1},
      );
      await v1.close();

      final db = await AppDatabase.open(factory: factory, path: path);
      addTearDown(db.close);

      expect(await db.getVersion(), AppDatabase.currentVersion);
      final order = (await OrdersDao(db)
          .findByLocalId(localId, ownerUserUuid: _owner))!;
      expect(order[OrdersTable.serverUuid], 'order-1');
      expect(order[OrdersTable.syncStatus], SyncStatus.pending.name);
      expect(order[OrdersTable.serverSnapshot], isNull);
      expect(order[OrdersTable.conflictReason], isNull);
      expect(await OrdersDao(db).fetchItems(localId), hasLength(1));
      expect((await SyncQueueDao(db).peek(_owner))![SyncQueueTable.payload], {
        'version': 1,
      });

      final settings = SettingsDao(db);
      await settings.write(_owner, SettingsKeys.themeMode, 'dark');
      expect(await settings.read(_owner, SettingsKeys.themeMode), 'dark');
      expect(await settings.read(_otherOwner, SettingsKeys.themeMode), isNull);

      // Apagar a preferência de um usuário não mexe na do outro.
      await settings.write(_otherOwner, SettingsKeys.themeMode, 'light');
      await settings.delete(_owner, SettingsKeys.themeMode);
      expect(await settings.read(_owner, SettingsKeys.themeMode), isNull);
      expect(await settings.read(_otherOwner, SettingsKeys.themeMode), 'light');
    });
  });

  group('daos', () {
    late Database db;
    late OrdersDao orders;
    late SyncQueueDao queue;

    setUp(() async {
      db = await AppDatabase.open(factory: factory, path: inMemoryDatabasePath);
      orders = OrdersDao(db);
      queue = SyncQueueDao(db);
    });
    tearDown(() => db.close());

    Future<int> saveLocal(Map<String, Object?> order) => orders.saveLocal(
      ownerUserUuid: _owner,
      order: order,
      items: [_item()],
      operation: SyncOperation.create,
      payload: {'customer_uuid': 'customer-1'},
    );

    test('fila é FIFO e filtra pelo usuário', () async {
      final localId = await saveLocal(_order());
      for (final operation in [SyncOperation.update, SyncOperation.status]) {
        await queue.enqueue(
          ownerUserUuid: _owner,
          orderLocalId: localId,
          operation: operation,
          payload: {'op': operation.name},
        );
      }

      final seen = <String>[];
      for (
        var entry = await queue.peek(_owner);
        entry != null;
        entry = await queue.peek(_owner)
      ) {
        seen.add(entry[SyncQueueTable.operation]! as String);
        await queue.remove(entry[SyncQueueTable.id]! as int);
      }

      expect(seen, ['create', 'update', 'status']);
      expect(await queue.peek(_otherOwner), isNull);
    });

    test('peek pula pedido em conflito e os pedidos de skipOrders', () async {
      final conflictId = await saveLocal(_order(serverUuid: 'order-1'));
      final failedId = await saveLocal(_order());
      final nextId = await saveLocal(_order());
      await orders.markConflict(conflictId, {
        'version': 2,
      }, ownerUserUuid: _owner);

      final entry = (await queue.peek(_owner, skipOrders: {failedId}))!;

      expect(entry[SyncQueueTable.orderLocalId], nextId);
      expect(
        (await queue.peek(_owner))![SyncQueueTable.orderLocalId],
        failedId,
      );
      expect(await queue.countPendingOrders(_owner), 3);
      expect(await queue.countPendingOrders(_otherOwner), 0);
    });

    test('edição antes do envio troca o payload do create', () async {
      final localId = await saveLocal(_order());

      await orders.saveLocal(
        ownerUserUuid: _owner,
        order: {OrdersTable.localId: localId, OrdersTable.notes: 'editado'},
        operation: SyncOperation.update,
        payload: {'customer_uuid': 'customer-2'},
      );

      final entry = (await queue.peek(_owner))!;
      expect(entry[SyncQueueTable.operation], SyncOperation.create.name);
      expect(entry[SyncQueueTable.payload], {'customer_uuid': 'customer-2'});
      expect(await queue.countByOrder(localId), 1);
    });

    test('create editado durante o envio vira update na fila', () async {
      final localId = await saveLocal(_order());
      final create = (await queue.peek(_owner))!;
      await queue.replaceCreatePayload(localId, {
        'customer_uuid': 'customer-2',
      });

      await orders.confirmSync(
        queueId: create[SyncQueueTable.id]! as int,
        localId: localId,
        sentPayload: {'customer_uuid': 'customer-1'},
        serverValues: {
          OrdersTable.serverUuid: 'order-1',
          OrdersTable.version: 1,
        },
      );

      final entry = (await queue.peek(_owner))!;
      expect(entry[SyncQueueTable.operation], SyncOperation.update.name);
      expect(entry[SyncQueueTable.payload], {'customer_uuid': 'customer-2'});
      final order = (await orders.findByLocalId(
        localId,
        ownerUserUuid: _owner,
      ))!;
      expect(order[OrdersTable.serverUuid], 'order-1');
      expect(order[OrdersTable.syncStatus], SyncStatus.pending.name);
    });

    test('confirmSync remove a cópia inserida pelo refresh no POST', () async {
      final localId = await saveLocal(_order());
      final create = (await queue.peek(_owner))!;
      // Refresh chegou antes da resposta do POST e inseriu o mesmo pedido.
      await orders.upsertFromServer(
        ownerUserUuid: _owner,
        order: _order(serverUuid: 'order-1'),
        items: [_item()],
      );

      await orders.confirmSync(
        queueId: create[SyncQueueTable.id]! as int,
        localId: localId,
        sentPayload: {'customer_uuid': 'customer-1'},
        serverValues: {
          OrdersTable.serverUuid: 'order-1',
          OrdersTable.version: 1,
        },
      );

      final page = await orders.fetchPage(
        ownerUserUuid: _owner,
        limit: 10,
        offset: 0,
      );
      expect(page.single[OrdersTable.localId], localId);
      expect(page.single[OrdersTable.serverUuid], 'order-1');
      expect(await queue.peek(_owner), isNull);
    });

    test(
      'fetchPage filtra sync_status e trata valor malicioso como dado',
      () async {
        await saveLocal(_order());
        Future<int> count(List<String> syncStatuses, {String? status}) async =>
            (await orders.fetchPage(
              ownerUserUuid: _owner,
              limit: 10,
              offset: 0,
              status: status,
              syncStatuses: syncStatuses,
            )).length;

        expect(
          await count([SyncStatus.pending.name, SyncStatus.conflict.name]),
          1,
        );
        expect(await count([SyncStatus.synced.name]), 0);
        expect(await count(["' OR 1=1 --"]), 0);
        expect(await count(const [], status: "' OR 1=1 --"), 0);
      },
    );

    test(
      'saveLocal é atômico: item inválido não grava pedido nem fila',
      () async {
        await expectLater(
          orders.saveLocal(
            ownerUserUuid: _owner,
            order: _order(),
            items: [_item(quantity: 0)],
            operation: SyncOperation.create,
            payload: const {},
          ),
          throwsA(isA<DatabaseException>()),
        );

        expect(
          await orders.fetchPage(ownerUserUuid: _owner, limit: 10, offset: 0),
          isEmpty,
        );
        expect(await queue.peek(_owner), isNull);
      },
    );

    test('upsertFromServer não sobrescreve pedido pending', () async {
      final localId = await saveLocal(_order(serverUuid: 'order-1'));

      final written = await orders.upsertFromServer(
        ownerUserUuid: _owner,
        order: _order(serverUuid: 'order-1', notes: 'do servidor'),
        items: const [],
      );

      expect(written, isFalse);
      final order = (await orders.findByLocalId(
        localId,
        ownerUserUuid: _owner,
      ))!;
      expect(order[OrdersTable.notes], '');
      expect(order[OrdersTable.syncStatus], SyncStatus.pending.name);
      expect(await orders.fetchItems(localId), hasLength(1));
    });

    test('upsertFromServer insere e atualiza pedido synced', () async {
      expect(
        await orders.upsertFromServer(
          ownerUserUuid: _owner,
          order: _order(serverUuid: 'order-1'),
        ),
        isTrue,
      );
      expect(
        await orders.upsertFromServer(
          ownerUserUuid: _owner,
          order: _order(serverUuid: 'order-1', notes: 'nova'),
          items: [_item()],
        ),
        isTrue,
      );

      final page = await orders.fetchPage(
        ownerUserUuid: _owner,
        limit: 10,
        offset: 0,
      );
      expect(page, hasLength(1));
      expect(page.first[OrdersTable.notes], 'nova');
      expect(page.first[OrdersTable.syncStatus], SyncStatus.synced.name);
    });

    test(
      'confirmSync só marca synced quando a fila do pedido esvazia',
      () async {
        final localId = await saveLocal(_order());
        await orders.saveLocal(
          ownerUserUuid: _owner,
          order: {OrdersTable.localId: localId, OrdersTable.notes: 'editado'},
          operation: SyncOperation.status,
          payload: const {},
        );

        final create = (await queue.peek(_owner))!;
        await orders.confirmSync(
          queueId: create[SyncQueueTable.id]! as int,
          localId: localId,
          sentPayload: {'customer_uuid': 'customer-1'},
          serverValues: {
            OrdersTable.serverUuid: 'order-1',
            OrdersTable.version: 1,
            OrdersTable.notes: '',
          },
        );

        var order = (await orders.findByLocalId(
          localId,
          ownerUserUuid: _owner,
        ))!;
        expect(order[OrdersTable.serverUuid], 'order-1');
        expect(order[OrdersTable.notes], 'editado');
        expect(order[OrdersTable.syncStatus], SyncStatus.pending.name);

        final update = (await queue.peek(_owner))!;
        await orders.confirmSync(
          queueId: update[SyncQueueTable.id]! as int,
          localId: localId,
          sentPayload: const {},
          serverValues: {OrdersTable.version: 2, OrdersTable.notes: 'editado'},
        );

        order = (await orders.findByLocalId(localId, ownerUserUuid: _owner))!;
        expect(order[OrdersTable.version], 2);
        expect(order[OrdersTable.syncStatus], SyncStatus.synced.name);
        expect(await queue.peek(_owner), isNull);
      },
    );

    test('conflito: marcar e resolver nos dois sentidos', () async {
      final keepId = await saveLocal(_order(serverUuid: 'order-1'));
      final useServerId = await saveLocal(_order(serverUuid: 'order-2'));

      for (final id in [keepId, useServerId]) {
        await orders.markConflict(id, {
          'version': 3,
          'notes': 'do servidor',
        }, ownerUserUuid: _owner);
      }
      final conflict = (await orders.findByLocalId(
        keepId,
        ownerUserUuid: _owner,
      ))!;
      expect(conflict[OrdersTable.syncStatus], SyncStatus.conflict.name);
      expect(conflict[OrdersTable.serverSnapshot], isNotNull);

      await orders.resolveConflictKeepLocal(
        keepId,
        serverVersion: 3,
        ownerUserUuid: _owner,
      );
      final kept = (await orders.findByLocalId(keepId, ownerUserUuid: _owner))!;
      expect(kept[OrdersTable.version], 3);
      expect(kept[OrdersTable.syncStatus], SyncStatus.pending.name);
      expect(kept[OrdersTable.serverSnapshot], isNull);
      expect(await queue.countByOrder(keepId), 1);

      await orders.resolveConflictUseServer(
        useServerId,
        serverOrder: {OrdersTable.notes: 'do servidor', OrdersTable.version: 3},
        items: [_item(), _item(position: 2)],
        ownerUserUuid: _owner,
      );
      final used = (await orders.findByLocalId(
        useServerId,
        ownerUserUuid: _owner,
      ))!;
      expect(used[OrdersTable.notes], 'do servidor');
      expect(used[OrdersTable.syncStatus], SyncStatus.synced.name);
      expect(await orders.fetchItems(useServerId), hasLength(2));
      expect(await queue.countByOrder(useServerId), 0);
    });

    test('delete remove itens e fila em cascata', () async {
      final localId = await saveLocal(_order());

      await orders.delete(localId, ownerUserUuid: _owner);

      expect(await orders.fetchItems(localId), isEmpty);
      expect(await queue.peek(_owner), isNull);
    });

    test('fetchPage: mais novos primeiro, por usuário, paginado', () async {
      await saveLocal(_order(createdAt: '2026-12-01T10:00:00.000Z'));
      await saveLocal(_order(createdAt: '2026-12-03T10:00:00.000Z'));
      await saveLocal(_order(createdAt: '2026-12-02T10:00:00.000Z'));
      await orders.saveLocal(
        ownerUserUuid: _otherOwner,
        order: _order(createdAt: '2026-12-04T10:00:00.000Z'),
        operation: SyncOperation.create,
        payload: const {},
      );

      final first = await orders.fetchPage(
        ownerUserUuid: _owner,
        limit: 2,
        offset: 0,
      );
      final second = await orders.fetchPage(
        ownerUserUuid: _owner,
        limit: 2,
        offset: 2,
      );

      expect(first.map((o) => o[OrdersTable.createdAt]), [
        '2026-12-03T10:00:00.000Z',
        '2026-12-02T10:00:00.000Z',
      ]);
      expect(second.map((o) => o[OrdersTable.createdAt]), [
        '2026-12-01T10:00:00.000Z',
      ]);
    });

    test('filtros de status e cliente somam e são parametrizados', () async {
      await saveLocal(_order(customerName: 'Mercado Bom Preço Ltda'));
      await saveLocal(_order(customerName: 'Mercado Central', status: 'sent'));
      await saveLocal(
        _order(customerName: 'Padaria Sol', status: 'sent')
          ..[OrdersTable.customerUuid] = 'customer-2',
      );

      Future<List<Object?>> names({
        String? status,
        String? customerUuid,
      }) async => (await orders.fetchPage(
        ownerUserUuid: _owner,
        limit: 10,
        offset: 0,
        status: status,
        customerUuid: customerUuid,
      )).map((o) => o[OrdersTable.customerName]).toList();

      expect(await names(status: 'sent'), hasLength(2));
      expect(await names(status: 'sent', customerUuid: 'customer-2'), [
        'Padaria Sol',
      ]);
      expect(await names(status: "' OR 1=1 --"), isEmpty);
      expect(await names(customerUuid: "' OR 1=1 --"), isEmpty);
      // Sem filtro: todos.
      expect(await names(), hasLength(3));
    });

    test('fetchSyncedRefs filtra pelo cliente e é parametrizado', () async {
      await orders.upsertFromServer(
        ownerUserUuid: _owner,
        order: _order(serverUuid: 'order-9'),
      );

      Future<List<Object?>> uuids(String customerUuid) async =>
          (await orders.fetchSyncedRefs(
            ownerUserUuid: _owner,
            customerUuid: customerUuid,
          )).map((o) => o[OrdersTable.serverUuid]).toList();

      expect(await uuids('customer-1'), ['order-9']);
      expect(await uuids("' OR 1=1 --"), isEmpty);
    });

    test('excluir pedido com create em envio põe o delete na fila', () async {
      final localId = await saveLocal(_order());
      orders.markSendingCreate(localId);

      expect(
        (await orders.findByLocalId(
          localId,
          ownerUserUuid: _owner,
        ))![OrdersTable.pendingDeletion],
        0,
      );
      await orders.deleteUnsent(ownerUserUuid: _owner, localId: localId);

      expect(
        (await orders.findByLocalId(
          localId,
          ownerUserUuid: _owner,
        ))![OrdersTable.pendingDeletion],
        1,
      );
      final first = (await queue.peek(_owner))!;
      expect(first[SyncQueueTable.operation], SyncOperation.create.name);
      await queue.remove(first[SyncQueueTable.id]! as int);
      expect(
        (await queue.peek(_owner))![SyncQueueTable.operation],
        SyncOperation.delete.name,
      );
      // Exclusão em conflito volta à lista com a flag.
      await orders.markConflict(localId, null, ownerUserUuid: _owner);
      final page = await orders.fetchPage(
        ownerUserUuid: _owner,
        limit: 10,
        offset: 0,
      );
      expect(page.single[OrdersTable.pendingDeletion], 1);

      orders.unmarkSendingCreate(localId);
      final other = await saveLocal(_order());
      await orders.deleteUnsent(ownerUserUuid: _owner, localId: other);
      expect(await orders.findByLocalId(other, ownerUserUuid: _owner), isNull);
    });

    test('produtos: ordem de nome e busca por nome ou sku', () async {
      final products = ProductsDao(db);
      await products.upsertAll([
        {
          ProductsTable.uuid: 'p-2',
          ProductsTable.sku: 'CAFE-500',
          ProductsTable.productName: 'Café Torrado 500g',
          ProductsTable.unit: 'UN',
          ProductsTable.price: '18.90',
          ProductsTable.active: 1,
          ProductsTable.createdAt: '2026-12-03T17:30:00.000Z',
        },
        {
          ProductsTable.uuid: 'p-1',
          ProductsTable.sku: 'ACU-1',
          ProductsTable.productName: 'açúcar 1kg',
          ProductsTable.unit: 'UN',
          ProductsTable.price: '5.40',
          ProductsTable.active: 1,
          ProductsTable.createdAt: '2026-12-03T17:30:00.000Z',
        },
      ]);

      final all = await products.fetchPage(limit: 10, offset: 0);
      expect(all.map((p) => p[ProductsTable.uuid]), ['p-1', 'p-2']);
      final bySku = await products.fetchPage(
        limit: 10,
        offset: 0,
        search: 'cafe-',
      );
      expect(bySku.single[ProductsTable.uuid], 'p-2');
      expect(
        await products.fetchPage(limit: 10, offset: 0, search: "' OR 1=1 --"),
        isEmpty,
      );
    });

    test('produtos: filtro não sincronizados combina com a busca', () async {
      final products = ProductsDao(db);
      Map<String, Object?> product(String uuid, String name) => {
        ProductsTable.uuid: uuid,
        ProductsTable.sku: 'SKU-$uuid',
        ProductsTable.productName: name,
        ProductsTable.unit: 'UN',
        ProductsTable.price: '1.00',
        ProductsTable.active: 1,
        ProductsTable.createdAt: '2026-12-03T17:30:00.000Z',
      };
      await products.upsertAll([
        product('p-1', 'Café A'),
        product('p-2', 'Café B'),
        product('p-3', 'Chá C'),
        product('p-4', 'Café D'),
      ]);
      for (final (uuid, status) in [
        ('p-2', SyncStatus.pending),
        ('p-3', SyncStatus.pending),
        ('p-4', SyncStatus.conflict),
      ]) {
        await db.update(
          ProductsTable.name,
          {ProductsTable.syncStatus: status.name},
          where: '${ProductsTable.uuid} = ?',
          whereArgs: [uuid],
        );
      }

      Future<List<Object?>> uuids({String? search}) async =>
          (await products.fetchPage(
            limit: 10,
            offset: 0,
            search: search,
            isUnsyncedOnly: true,
          )).map((p) => p[ProductsTable.uuid]).toList();

      expect(await uuids(), ['p-2', 'p-4', 'p-3']);
      expect(await uuids(search: 'café'), ['p-2', 'p-4']);
      expect(await uuids(search: "' OR 1=1 --"), isEmpty);
    });

    test('clientes: filtro não sincronizados combina com a busca', () async {
      final customers = CustomersDao(db);
      Map<String, Object?> customer(String uuid, String name) => {
        CustomersTable.uuid: uuid,
        CustomersTable.customerName: name,
        CustomersTable.document: 'doc-$uuid',
        CustomersTable.city: 'São Paulo',
        CustomersTable.state: 'SP',
        CustomersTable.createdAt: '2026-12-0${uuid.substring(2)}T10:00:00.000Z',
      };
      await customers.upsertAll([
        customer('c-1', 'Mercado A'),
        customer('c-2', 'Mercado B'),
        customer('c-3', 'Padaria C'),
      ]);
      for (final uuid in ['c-2', 'c-3']) {
        await db.update(
          CustomersTable.name,
          {CustomersTable.syncStatus: SyncStatus.pending.name},
          where: '${CustomersTable.uuid} = ?',
          whereArgs: [uuid],
        );
      }

      Future<List<Object?>> uuids({String? search}) async =>
          (await customers.fetchPage(
            limit: 10,
            offset: 0,
            search: search,
            isUnsyncedOnly: true,
          )).map((c) => c[CustomersTable.uuid]).toList();

      expect(await uuids(), ['c-3', 'c-2']);
      expect(await uuids(search: 'mercado'), ['c-2']);
      expect(await customers.fetchPage(limit: 10, offset: 0), hasLength(3));
    });

    test('clientes: filtra por UF e CNPJ com ou sem máscara', () async {
      final customers = CustomersDao(db);
      Map<String, Object?> customer(String uuid, String doc, String uf) => {
        CustomersTable.uuid: uuid,
        CustomersTable.customerName: 'Mercado $uuid',
        CustomersTable.document: doc,
        CustomersTable.city: 'Cidade',
        CustomersTable.state: uf,
        CustomersTable.createdAt: '2026-12-0${uuid.substring(2)}T10:00:00.000Z',
      };
      await customers.upsertAll([
        customer('c-1', '11.222.333/0001-81', 'SP'),
        customer('c-2', '11444777000161', 'RJ'),
        customer('c-3', '45.723.174/0001-10', 'SP'),
      ]);

      Future<List<Object?>> uuids({
        String? search,
        String? state,
        String? document,
      }) async => (await customers.fetchPage(
        limit: 10,
        offset: 0,
        search: search,
        state: state,
        document: document,
      )).map((c) => c[CustomersTable.uuid]).toList();

      expect(await uuids(state: 'SP'), ['c-3', 'c-1']);
      expect(await uuids(state: 'rj'), ['c-2']);
      expect(await uuids(document: '11222333000181'), ['c-1']);
      expect(await uuids(document: '11.444.777/0001-61'), ['c-2']);
      expect(await uuids(document: '11222333000181', state: 'RJ'), isEmpty);
      expect(await uuids(search: 'c-3', state: 'SP'), ['c-3']);
      expect(await uuids(state: "' OR 1=1 --"), isEmpty);
      expect(await uuids(document: "' OR 1=1 --"), isEmpty);
    });

    test(
      'produtos: picker sem inativos; nome igual desempata pelo uuid',
      () async {
        final products = ProductsDao(db);
        Map<String, Object?> product(String uuid, {required int active}) => {
          ProductsTable.uuid: uuid,
          ProductsTable.sku: 'SKU-$uuid',
          ProductsTable.productName: 'Café Torrado 500g',
          ProductsTable.unit: 'UN',
          ProductsTable.price: '18.90',
          ProductsTable.active: active,
          ProductsTable.createdAt: '2026-12-03T17:30:00.000Z',
        };
        await products.upsertAll([
          product('p-3', active: 1),
          product('p-1', active: 0),
          product('p-2', active: 1),
        ]);

        Future<List<Object?>> uuids({
          int limit = 10,
          int offset = 0,
          String? search,
          bool? isActive,
        }) async => (await products.fetchPage(
          limit: limit,
          offset: offset,
          search: search,
          isActive: isActive,
        )).map((p) => p[ProductsTable.uuid]).toList();

        expect(await uuids(), ['p-1', 'p-2', 'p-3']);
        expect(await uuids(isActive: true), ['p-2', 'p-3']);
        expect(await uuids(isActive: false), ['p-1']);
        expect(await uuids(search: 'SKU-p-1', isActive: true), isEmpty);
        expect(await uuids(search: "' OR 1=1 --", isActive: false), isEmpty);
        // Páginas de 1 item: nenhum repetido nem omitido.
        expect(
          [
            ...await uuids(limit: 1),
            ...await uuids(limit: 1, offset: 1),
            ...await uuids(limit: 1, offset: 2),
          ],
          ['p-1', 'p-2', 'p-3'],
        );
      },
    );

    test('produtos: fetchByUuids ignora ausentes e é parametrizado', () async {
      final products = ProductsDao(db);
      await products.upsertAll([
        for (var i = 0; i < 600; i++)
          {
            ProductsTable.uuid: 'p-$i',
            ProductsTable.sku: 'SKU-$i',
            ProductsTable.productName: 'Produto $i',
            ProductsTable.unit: 'UN',
            ProductsTable.price: '1.00',
            ProductsTable.active: 1,
            ProductsTable.createdAt: '2026-12-03T17:30:00.000Z',
          },
      ]);

      Future<Set<Object?>> uuids(Set<String> wanted) async =>
          (await products.fetchByUuids(wanted))
              .map((p) => p[ProductsTable.uuid])
              .toSet();

      expect(await uuids({'p-1', 'p-7', 'gone'}), {'p-1', 'p-7'});
      expect(await uuids({}), isEmpty);
      expect(await uuids({"' OR 1=1 --"}), isEmpty);
      // Mais uuids que o lote de uma query: todos voltam.
      expect(
        await uuids({for (var i = 0; i < 600; i++) 'p-$i'}),
        hasLength(600),
      );
    });
  });

  group('isolamento por dono', () {
    late Database db;
    late OrdersDao orders;
    late SyncQueueDao queue;
    late SettingsDao settings;

    setUp(() async {
      db = await AppDatabase.open(factory: factory, path: inMemoryDatabasePath);
      orders = OrdersDao(db);
      queue = SyncQueueDao(db);
      settings = SettingsDao(db);
    });
    tearDown(() => db.close());

    Future<int> saveFor(String owner, {String? serverUuid}) => orders.saveLocal(
      ownerUserUuid: owner,
      order: _order(serverUuid: serverUuid),
      items: [_item()],
      operation: SyncOperation.create,
      payload: {'customer_uuid': 'customer-1'},
    );

    Future<int> count(String table) async =>
        (await db.rawQuery('SELECT COUNT(*) AS total FROM $table'))
                .first['total']!
            as int;

    for (final intruder in [_otherOwner, "' OR 1=1 --"]) {
      test(
        'local_id do dono não é lido nem alterado por "$intruder"',
        () async {
          final localId = await saveFor(_owner, serverUuid: 'order-1');

          expect(
            await orders.findByLocalId(localId, ownerUserUuid: intruder),
            isNull,
          );
          await orders.markConflict(localId, null, ownerUserUuid: intruder);
          await orders.resolveConflictKeepLocal(
            localId,
            ownerUserUuid: intruder,
            serverVersion: 9,
          );
          await orders.resolveConflictUseServer(
            localId,
            ownerUserUuid: intruder,
            serverOrder: {OrdersTable.notes: 'invasor'},
            items: const [],
          );
          await orders.deleteUnsent(ownerUserUuid: intruder, localId: localId);
          await orders.delete(localId, ownerUserUuid: intruder);
          await expectLater(
            orders.saveLocal(
              ownerUserUuid: intruder,
              order: {
                OrdersTable.localId: localId,
                OrdersTable.notes: 'invasor',
              },
              operation: SyncOperation.update,
              payload: const {},
            ),
            throwsStateError,
          );

          final order = (await orders.findByLocalId(
            localId,
            ownerUserUuid: _owner,
          ))!;
          expect(order[OrdersTable.syncStatus], SyncStatus.pending.name);
          expect(order[OrdersTable.notes], '');
          expect(order[OrdersTable.version], isNull);
          expect(await orders.fetchItems(localId), hasLength(1));
          expect(await queue.countByOrder(localId), 1);
          expect(await queue.countPendingOrders(intruder), 0);
        },
      );
    }

    test("deleteOwnerData com \"' OR 1=1 --\" não apaga outro dono", () async {
      final mine = await saveFor(_owner);
      await settings.write(_owner, SettingsKeys.themeMode, 'dark');

      await orders.deleteOwnerData("' OR 1=1 --");

      expect(
        await orders.findByLocalId(mine, ownerUserUuid: _owner),
        isNotNull,
      );
      expect(await queue.countPendingOrders(_owner), 1);
      expect(await settings.read(_owner, SettingsKeys.themeMode), 'dark');
    });

    test('deleteOwnerData apaga só os dados do dono; catálogo fica', () async {
      await saveFor(_owner);
      await saveFor(_owner, serverUuid: 'order-1');
      final otherId = await saveFor(_otherOwner, serverUuid: 'order-1');
      await settings.write(_owner, SettingsKeys.themeMode, 'dark');
      await settings.write(_otherOwner, SettingsKeys.themeMode, 'light');
      await db.insert(CustomersTable.name, {
        CustomersTable.uuid: 'customer-1',
        CustomersTable.customerName: 'Mercado Bom Preço Ltda',
        CustomersTable.document: '11222333000181',
        CustomersTable.createdAt: '2026-12-01T00:00:00.000Z',
      });
      await ProductsDao(db).upsertAll([
        {
          ProductsTable.uuid: 'product-1',
          ProductsTable.sku: 'CAF-500',
          ProductsTable.productName: 'Café Torrado 500g',
          ProductsTable.unit: 'un',
          ProductsTable.price: '18.90',
          ProductsTable.active: 1,
          ProductsTable.createdAt: '2026-12-01T00:00:00.000Z',
        },
      ]);
      await db.insert(UsersTable.name, {
        UsersTable.uuid: 'u-1',
        UsersTable.userName: 'Bia',
        UsersTable.email: 'bia@example.com',
        UsersTable.type: 'seller',
        UsersTable.createdAt: '2026-12-01T00:00:00.000Z',
      });

      await orders.deleteOwnerData(_owner);

      // Cache de usuários sai inteiro (LGPD).
      expect(await count(UsersTable.name), 0);
      expect(
        await orders.fetchPage(ownerUserUuid: _owner, limit: 10, offset: 0),
        isEmpty,
      );
      expect(await queue.countPendingOrders(_owner), 0);
      expect(await settings.read(_owner, SettingsKeys.themeMode), isNull);
      expect(
        await orders.findByLocalId(otherId, ownerUserUuid: _otherOwner),
        isNotNull,
      );
      expect(await orders.fetchItems(otherId), hasLength(1));
      expect(await queue.countPendingOrders(_otherOwner), 1);
      expect(await settings.read(_otherOwner, SettingsKeys.themeMode), 'light');
      expect(await count(OrderItemsTable.name), 1);
      expect(await count(CustomersTable.name), 1);
      expect(await count(ProductsTable.name), 1);
    });
  });
}
