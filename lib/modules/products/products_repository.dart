import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/products_api.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/products_dao.dart';
import 'package:field_orders/shared/models/catalog_operation.dart';
import 'package:field_orders/shared/models/local_uuid.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/network/api_constants.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/utils/api_field_names.dart';

class ProductsRepository {
  ProductsRepository(this._dao, this._api);

  final ProductsDao _dao;
  final ProductsApi _api;
  final _localChanges = StreamController<void>.broadcast();

  Stream<void> get localChanges => _localChanges.stream;

  void dispose() => _localChanges.close();

  Future<List<Product>> fetchPage({
    required int page,
    String? search,
    bool? isActive,
    bool isUnsyncedOnly = false,
  }) async {
    final rows = await _dao.fetchPage(
      limit: ApiConstants.defaultPageSize,
      offset: (page - 1) * ApiConstants.defaultPageSize,
      search: search,
      isActive: isActive,
      isUnsyncedOnly: isUnsyncedOnly,
    );
    return rows.map(Product.fromRow).toList();
  }

  Future<Map<String, Product>> findByUuids(Set<String> uuids) async {
    final rows = await _dao.fetchByUuids(uuids);
    return {
      for (final product in rows.map(Product.fromRow)) product.uuid: product,
    };
  }

  Future<Product?> findByUuid(String uuid, {String? sku}) async {
    final rows = await _dao.fetchByUuids({uuid});
    final row = rows.isNotEmpty
        ? rows.first
        : sku != null && LocalUuid.isLocal(uuid)
        ? await _dao.findBySku(sku)
        : null;
    return row == null ? null : Product.fromRow(row);
  }

  Future<bool> refresh({
    required int page,
    String? search,
    bool? isActive,
  }) async {
    final response = await _api.list(
      page: page,
      search: search,
      active: isActive,
    );
    await _dao.upsertAll(
      response.data.map((product) => product.toRow()).toList(),
    );
    return response.meta?.hasNextPage ?? false;
  }

  Future<Map<String, String>?> save(
    Product product, {
    required bool isNew,
    required bool isOnline,
    required String ownerUserUuid,
  }) async {
    if (isOnline && (isNew || product.syncStatus == SyncStatus.synced)) {
      try {
        final saved = await (isNew
            ? _api.create(product.toPayload())
            : _api.update(product.uuid, product.toPayload()));
        await _dao.upsertAll([saved.toRow()]);
        return null;
      } on ApiException catch (error) {
        if (error.status == 409 || error.status == 422) {
          final errors = error.errors;
          return errors == null || errors.isEmpty
              ? {'sku': ApiFieldNames.translate(error.message)}
              : ApiFieldNames.translateErrors(errors);
        }
        if (!error.isNetworkError) rethrow;
      }
    }
    if (await _dao.hasSku(product.sku, exceptUuid: product.uuid)) {
      return {'sku': duplicateSkuMessage};
    }
    await (isNew
        ? create(product, ownerUserUuid: ownerUserUuid)
        : update(product, ownerUserUuid: ownerUserUuid));
    return null;
  }

  static const duplicateSkuMessage = 'Já existe um produto com este SKU.';

  Future<String> create(
    Product product, {
    required String ownerUserUuid,
  }) async {
    final uuid = await _dao.saveLocal(
      ownerUserUuid: ownerUserUuid,
      row: product.toRow(),
      operation: CatalogOperation.create,
      payload: product.toPayload(),
    );
    _localChanges.add(null);
    return uuid;
  }

  Future<void> useServerVersion(Product product) async {
    final server = LocalUuid.isLocal(product.uuid)
        ? product.serverSnapshot ??
              (throw StateError('Produto ${product.uuid} sem snapshot'))
        : await _api.get(product.uuid);
    await _dao.useServer(uuid: product.uuid, serverRow: server.toRow());
    _localChanges.add(null);
  }

  Future<void> update(Product product, {required String ownerUserUuid}) async {
    await _dao.saveLocal(
      ownerUserUuid: ownerUserUuid,
      row: product.toRow(),
      operation: CatalogOperation.update,
      payload: product.toPayload(),
    );
    _localChanges.add(null);
  }

  Future<void> delete(String uuid, {required String ownerUserUuid}) async {
    await _dao.deleteLocal(ownerUserUuid: ownerUserUuid, uuid: uuid);
    _localChanges.add(null);
  }
}

final productsRepositoryProvider = Provider<ProductsRepository>((ref) {
  final repository = ProductsRepository(
    ref.watch(productsDaoProvider),
    ref.watch(productsApiProvider),
  );
  ref.onDispose(repository.dispose);
  return repository;
});
