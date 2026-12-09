import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/models/product_unit.dart';
import 'package:field_orders/modules/products/products_api.dart';
import 'package:field_orders/modules/products/products_repository.dart';
import 'package:field_orders/shared/database/app_database.dart';
import 'package:field_orders/shared/database/catalog_sync_queue_dao.dart';
import 'package:field_orders/shared/database/products_dao.dart';
import 'package:field_orders/shared/models/catalog_operation.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockProductsApi extends Mock implements ProductsApi {}

void main() {
  sqfliteFfiInit();

  const owner = 'user-1';

  late Database db;
  late ProductsRepository repository;

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    repository = ProductsRepository(ProductsDao(db), MockProductsApi());
  });
  tearDown(() => db.close());

  Product product(String uuid, {bool isActive = true}) => Product(
    uuid: uuid,
    sku: 'SKU-$uuid',
    name: 'Produto $uuid',
    unit: ProductUnit.un,
    price: 10,
    isActive: isActive,
    createdAt: DateTime(2026, 12, 3),
  );

  Future<void> saveOffline(Product product, {required bool isNew}) async {
    final errors = await repository.save(
      product,
      isNew: isNew,
      isOnline: false,
      ownerUserUuid: owner,
    );
    expect(errors, isNull);
  }

  test(
    'should save locally and enqueue as pending when creating offline',
    () async {
      await saveOffline(product('new'), isNew: true);

      final saved = (await repository.fetchPage(page: 1)).single;
      expect(saved.syncStatus, SyncStatus.pending);
      expect(
        await CatalogSyncQueueDao(db)
            .has(saved.uuid, operation: CatalogOperation.create),
        isTrue,
      );
    },
  );

  test('should change and enqueue the active flag offline', () async {
    await ProductsDao(db).upsertAll([product('p-1').toRow()]);

    await saveOffline(product('p-1').copyWith(isActive: false), isNew: false);

    final saved = (await repository.findByUuid('p-1'))!;
    expect(saved.isActive, isFalse);
    expect(saved.syncStatus, SyncStatus.pending);
    expect(
      await CatalogSyncQueueDao(db)
          .has('p-1', operation: CatalogOperation.update),
      isTrue,
    );
  });

  test('should filter active and inactive products', () async {
    await ProductsDao(db).upsertAll([
      product('p-1').toRow(),
      product('p-2', isActive: false).toRow(),
    ]);

    final active = await repository.fetchPage(page: 1, isActive: true);
    final inactive = await repository.fetchPage(page: 1, isActive: false);

    expect(active.map((product) => product.uuid), ['p-1']);
    expect(inactive.map((product) => product.uuid), ['p-2']);
  });

  test(
    'should not return all products when searching with malicious SQL',
    () async {
      await ProductsDao(db)
          .upsertAll([product('p-1').toRow(), product('p-2').toRow()]);

      final found = await repository.fetchPage(page: 1, search: "' OR 1=1 --");

      expect(found, isEmpty);
      expect(await repository.fetchPage(page: 1), hasLength(2));
    },
  );
}
