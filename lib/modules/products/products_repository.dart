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

/// Lista sempre do cache SQLite; cadastro, edição e exclusão gravam local,
/// entram na fila do catálogo e avisam [localChanges] (o sync envia se online).
class ProductsRepository {
  ProductsRepository(this._dao, this._api);

  final ProductsDao _dao;
  final ProductsApi _api;
  final _localChanges = StreamController<void>.broadcast();

  /// Emite a cada alteração local da fila; o sync escuta para enviar na hora.
  Stream<void> get localChanges => _localChanges.stream;

  void dispose() => _localChanges.close();

  /// [page] começa em 1; [isActiveOnly] para o picker do pedido;
  /// [isUnsyncedOnly] para o chip "Não sincronizados".
  Future<List<Product>> fetchPage({
    required int page,
    String? search,
    bool isActiveOnly = false,
    bool isUnsyncedOnly = false,
  }) async {
    final rows = await _dao.fetchPage(
      limit: ApiConstants.defaultPageSize,
      offset: (page - 1) * ApiConstants.defaultPageSize,
      search: search,
      isActiveOnly: isActiveOnly,
      isUnsyncedOnly: isUnsyncedOnly,
    );
    return rows.map(Product.fromRow).toList();
  }

  /// Produtos do cache com estes [uuids], por uuid; quem não está no cache
  /// fica de fora do mapa.
  Future<Map<String, Product>> findByUuids(Set<String> uuids) async {
    final rows = await _dao.fetchByUuids(uuids);
    return {
      for (final product in rows.map(Product.fromRow)) product.uuid: product,
    };
  }

  /// Produto do cache, ou null se não existe mais. Uuid provisório que o sync
  /// já trocou pelo do servidor: acha pelo [sku].
  // shortcut: supõe sku único no cache; se repetir, gravar o par temp→servidor.
  Future<Product?> findByUuid(String uuid, {String? sku}) async {
    final rows = await _dao.fetchByUuids({uuid});
    final row = rows.isNotEmpty
        ? rows.first
        : sku != null && LocalUuid.isLocal(uuid)
        ? await _dao.findBySku(sku)
        : null;
    return row == null ? null : Product.fromRow(row);
  }

  /// Baixa a [page] do servidor para o cache. Retorna se há próxima página.
  Future<bool> refresh({required int page, String? search}) async {
    final response = await _api.list(page: page, search: search);
    await _dao.upsertAll(
      response.data.map((product) => product.toRow()).toList(),
    );
    return response.meta?.hasNextPage ?? false;
  }

  /// Cria ([isNew]) ou edita. Retorna erros por campo (chave = campo da API)
  /// ou null se salvou. [isOnline] com item já sincronizado: chama a API e
  /// grava o retorno como synced; recusa (409/422) não grava nada; sem
  /// resposta do servidor cai no caminho offline. Offline: SKU repetido no
  /// cache é erro; senão grava pendente na fila.
  Future<Map<String, String>?> save(
    Product product, {
    required bool isNew,
    required bool isOnline,
    required String ownerUserUuid,
  }) async {
    // Pendente ou recusado tem fila: a edição segue nela, na ordem.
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

  /// Grava o produto novo como pendente; retorna o uuid provisório
  /// (`local-…`), trocado pelo do servidor no sync.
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

  /// "Usar o do servidor" no conflito/erro: descarta a alteração local e a
  /// fila. Create em conflito vira o produto que já tem o sku (pedidos
  /// pendentes passam a usá-lo e saem no próximo sync); edição volta ao
  /// produto do servidor (GET; 404 sobe como [ApiException]).
  Future<void> useServerVersion(Product product) async {
    final server = LocalUuid.isLocal(product.uuid)
        ? product.serverSnapshot ??
              (throw StateError('Produto ${product.uuid} sem snapshot'))
        : await _api.get(product.uuid);
    await _dao.useServer(uuid: product.uuid, serverRow: server.toRow());
    _localChanges.add(null);
  }

  /// Grava a edição como pendente ("Editar e reenviar"). Produto em
  /// conflito/erro sai dele e é reenviado com estes dados.
  Future<void> update(Product product, {required String ownerUserUuid}) async {
    await _dao.saveLocal(
      ownerUserUuid: ownerUserUuid,
      row: product.toRow(),
      operation: CatalogOperation.update,
      payload: product.toPayload(),
    );
    _localChanges.add(null);
  }

  /// Criado offline (ainda não enviado): apaga local, sem chamada. Senão some
  /// da lista e o DELETE vai na fila.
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
