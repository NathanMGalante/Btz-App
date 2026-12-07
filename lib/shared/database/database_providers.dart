import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:field_orders/shared/database/catalog_sync_queue_dao.dart';
import 'package:field_orders/shared/database/customers_dao.dart';
import 'package:field_orders/shared/database/orders_dao.dart';
import 'package:field_orders/shared/database/products_dao.dart';
import 'package:field_orders/shared/database/settings_dao.dart';
import 'package:field_orders/shared/database/sync_queue_dao.dart';
import 'package:field_orders/shared/database/users_dao.dart';
import 'package:sqflite/sqflite.dart';

/// Aberto no `main` com `AppDatabase.open` e injetado via `overrideWithValue`.
final appDatabaseProvider = Provider<Database>(
  (ref) => throw UnimplementedError('appDatabaseProvider não foi sobrescrito'),
);

// DAOs: um por tabela, todos sobre o mesmo banco.
final ordersDaoProvider = Provider<OrdersDao>(
  (ref) => OrdersDao(ref.watch(appDatabaseProvider)),
);

final customersDaoProvider = Provider<CustomersDao>(
  (ref) => CustomersDao(ref.watch(appDatabaseProvider)),
);

final productsDaoProvider = Provider<ProductsDao>(
  (ref) => ProductsDao(ref.watch(appDatabaseProvider)),
);

final syncQueueDaoProvider = Provider<SyncQueueDao>(
  (ref) => SyncQueueDao(ref.watch(appDatabaseProvider)),
);

final catalogSyncQueueDaoProvider = Provider<CatalogSyncQueueDao>(
  (ref) => CatalogSyncQueueDao(ref.watch(appDatabaseProvider)),
);

final settingsDaoProvider = Provider<SettingsDao>(
  (ref) => SettingsDao(ref.watch(appDatabaseProvider)),
);

final usersDaoProvider = Provider<UsersDao>(
  (ref) => UsersDao(ref.watch(appDatabaseProvider)),
);
