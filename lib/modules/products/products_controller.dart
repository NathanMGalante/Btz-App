import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/products_repository.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';

class ProductsController extends Notifier<String> {
  @override
  String build() => '';

  ProductsRepository get _repository => ref.read(productsRepositoryProvider);

  void setSearch(String search) => state = search;

  Future<List<Product>> fetchPage(
    int page, {
    required void Function(String message) onRefreshError,
    bool isUnsyncedOnly = false,
    bool? isActive,
  }) async {
    if (!isUnsyncedOnly &&
        await ref.read(connectivityServiceProvider).isOnline()) {
      try {
        await _repository.refresh(
          page: page,
          search: state,
          isActive: isActive,
        );
      } on ApiException catch (error) {
        onRefreshError(error.message);
      }
    }
    return _repository.fetchPage(
      page: page,
      search: state,
      isActive: isActive,
      isUnsyncedOnly: isUnsyncedOnly,
    );
  }

  Future<Map<String, String>?> setActive(Product product, bool isActive) =>
      save(product.copyWith(isActive: isActive), isNew: false);

  Future<Map<String, String>?> save(
    Product product, {
    required bool isNew,
  }) async {
    final repository = _repository;
    final ownerUserUuid = _ownerUserUuid;
    final isOnline = await ref.read(connectivityServiceProvider).isOnline();
    return repository.save(
      product,
      isNew: isNew,
      isOnline: isOnline,
      ownerUserUuid: ownerUserUuid,
    );
  }

  Future<void> delete(Product product) async {
    await _repository.delete(product.uuid, ownerUserUuid: _ownerUserUuid);
  }

  String get _ownerUserUuid => ref.read(sessionControllerProvider).user!.uuid;
}

final productsControllerProvider =
    NotifierProvider.autoDispose<ProductsController, String>(
      ProductsController.new,
    );
