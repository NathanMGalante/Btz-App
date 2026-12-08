import 'dart:io';

import 'package:field_orders/shared/database/app_database.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/database/orders_dao.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _owner = 'user-1';
const _oldVersion = 1;

void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfiNoIsolate;
  late String path;

  setUp(() {
    final dir = Directory.systemTemp.createTempSync('pedidos_db_');
    addTearDown(() => dir.deleteSync(recursive: true));
    path = join(dir.path, AppDatabase.fileName);
  });

  test('should open at the current version on a fresh install', () async {
    final db = await AppDatabase.open(factory: factory, path: path);
    addTearDown(db.close);

    expect(await db.getVersion(), AppDatabase.currentVersion);
  });

  test('should keep the orders when upgrading from the old version', () async {
    final old = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: _oldVersion,
        onCreate: (db, version) => AppDatabase.migrate(db, 0, version),
      ),
    );
    final localId = await old.insert(OrdersTable.name, {
      OrdersTable.serverUuid: 'order-1',
      OrdersTable.status: 'draft',
      OrdersTable.customerUuid: 'customer-1',
      OrdersTable.customerName: 'Mercado Bom Preço Ltda',
      OrdersTable.customerDocument: '11.222.333/0001-81',
      OrdersTable.total: '37.80',
      OrdersTable.createdAt: '2026-12-04T13:00:00.000Z',
      OrdersTable.updatedAt: '2026-12-04T13:00:00.000Z',
      OrdersTable.ownerUserUuid: _owner,
      OrdersTable.version: 1,
      OrdersTable.syncStatus: SyncStatus.pending.name,
    });
    await old.close();

    final db = await AppDatabase.open(factory: factory, path: path);
    addTearDown(db.close);

    expect(await db.getVersion(), AppDatabase.currentVersion);
    final order = (await OrdersDao(db)
        .findByLocalId(localId, ownerUserUuid: _owner))!;
    expect(order[OrdersTable.serverUuid], 'order-1');
    expect(order[OrdersTable.syncStatus], SyncStatus.pending.name);
  });
}
