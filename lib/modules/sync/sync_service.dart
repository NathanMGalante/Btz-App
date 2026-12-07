import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:field_orders/modules/customers/customers_api.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/orders_api.dart';
import 'package:field_orders/modules/products/products_api.dart';
import 'package:field_orders/shared/database/catalog_sync_queue_dao.dart';
import 'package:field_orders/shared/database/customers_dao.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/database/database_tables.dart';
import 'package:field_orders/shared/database/orders_dao.dart';
import 'package:field_orders/shared/database/products_dao.dart';
import 'package:field_orders/shared/database/sync_queue_dao.dart';
import 'package:field_orders/shared/models/catalog_entity.dart';
import 'package:field_orders/shared/models/catalog_operation.dart';
import 'package:field_orders/shared/models/local_uuid.dart';
import 'package:field_orders/shared/models/sync_operation.dart';
import 'package:field_orders/shared/network/api_constants.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/utils/api_field_names.dart';

/// Envia a fila do catálogo (R5) e depois a de pedidos (R6, R8).
class SyncService {
  const SyncService(
    this._ordersDao,
    this._queueDao,
    this._api,
    this._catalogQueueDao,
    this._customersDao,
    this._productsDao,
    this._customersApi,
    this._productsApi,
  );

  final OrdersDao _ordersDao;
  final SyncQueueDao _queueDao;
  final OrdersApi _api;
  final CatalogSyncQueueDao _catalogQueueDao;
  final CustomersDao _customersDao;
  final ProductsDao _productsDao;
  final CustomersApi _customersApi;
  final ProductsApi _productsApi;

  static const goneMessage = 'Não existe mais no servidor.';
  static const customerGoneMessage = 'Cliente não existe mais.';
  static const productGoneMessage = 'Produto não existe mais.';

  /// Envia a fila do catálogo e depois a de pedidos de [ownerUserUuid]:
  /// pedido pode depender de cliente/produto criado offline. Falha de rede
  /// para tudo; o primeiro outro erro é relançado no fim.
  Future<void> run(
    String ownerUserUuid, {
    required bool Function() canContinue,
    Future<void> Function()? onSent,
  }) async {
    final catalogFailure = await _runCatalog(
      ownerUserUuid,
      canContinue: canContinue,
      onSent: onSent,
    );
    await _runOrders(ownerUserUuid, canContinue: canContinue, onSent: onSent);
    if (catalogFailure != null) throw catalogFailure;
  }

  /// Clientes/produtos em ordem FIFO. Falha de rede para tudo e deixa a
  /// entrada intacta; 409 (CNPJ/sku duplicado) vira conflito com o registro
  /// do servidor que já usa o valor; 422 e PUT 404 viram "Erro" com o
  /// motivo; 404 no DELETE = já excluído; outros erros (5xx, 401 = chave
  /// inválida: cliente `public`, não derruba a sessão) só tiram o item deste
  /// envio. Retorna o primeiro erro que não é de rede.
  Future<ApiException?> _runCatalog(
    String ownerUserUuid, {
    required bool Function() canContinue,
    Future<void> Function()? onSent,
  }) async {
    final failedItems = <String>{};
    ApiException? firstFailure;

    while (canContinue()) {
      final entry = await _catalogQueueDao.peek(
        ownerUserUuid,
        skipEntityUuids: failedItems,
      );
      if (entry == null) break;

      final queueId = entry[CatalogSyncQueueTable.id]! as int;
      final entity = CatalogEntity.values.byName(
        entry[CatalogSyncQueueTable.entity]! as String,
      );
      final uuid = entry[CatalogSyncQueueTable.entityUuid]! as String;
      final operation = CatalogOperation.values.byName(
        entry[CatalogSyncQueueTable.operation]! as String,
      );
      try {
        await _sendCatalog(
          ownerUserUuid: ownerUserUuid,
          queueId: queueId,
          entity: entity,
          uuid: uuid,
          operation: operation,
          payload:
              entry[CatalogSyncQueueTable.payload]! as Map<String, dynamic>,
        );
        await onSent?.call();
      } on ApiException catch (error) {
        if (error.isNetworkError) rethrow;
        if (operation == CatalogOperation.delete &&
            error.status == HttpStatus.notFound) {
          await _productsDao.confirmDelete(queueId: queueId, uuid: uuid);
          await onSent?.call();
          continue;
        }
        firstFailure ??= error;
        // PUT 404: excluído no servidor (ex.: outro aparelho). Uuid local
        // nunca existiu lá: não é "não existe mais".
        final isGone =
            operation == CatalogOperation.update &&
            error.status == HttpStatus.notFound &&
            !LocalUuid.isLocal(uuid);
        if (isGone ||
            error.status == ApiConstants.conflictStatus ||
            error.status == ApiConstants.validationStatus) {
          final snapshot = error.status == ApiConstants.conflictStatus
              ? await _findDuplicate(entity, uuid, entry)
              : null;
          await _rejectCatalog(
            queueId,
            entity,
            uuid,
            isGone ? goneMessage : ApiFieldNames.translate(error.message),
            snapshot,
          );
          continue;
        }
        failedItems.add(uuid);
      }
    }
    return firstFailure;
  }

  /// Faz a chamada da [operation] e grava a resposta do servidor no cache.
  Future<void> _sendCatalog({
    required String ownerUserUuid,
    required int queueId,
    required CatalogEntity entity,
    required String uuid,
    required CatalogOperation operation,
    required Map<String, dynamic> payload,
  }) async {
    switch (operation) {
      case CatalogOperation.create:
        await _catalogDao(entity).confirmCreate(
          ownerUserUuid: ownerUserUuid,
          queueId: queueId,
          tempUuid: uuid,
          sentPayload: payload,
          serverRow: switch (entity) {
            CatalogEntity.customer => (await _customersApi.create(
              payload,
            )).toMap(),
            CatalogEntity.product => (await _productsApi.create(
              payload,
            )).toRow(),
          },
        );
      case CatalogOperation.update:
        await _catalogDao(entity).confirmSync(
          queueId: queueId,
          uuid: uuid,
          sentPayload: payload,
          serverRow: switch (entity) {
            CatalogEntity.customer => (await _customersApi.update(
              uuid,
              payload,
            )).toMap(),
            CatalogEntity.product => (await _productsApi.update(
              uuid,
              payload,
            )).toRow(),
          },
        );
      case CatalogOperation.delete:
        // Só produto tem exclusão na API.
        await _productsApi.delete(uuid);
        await _productsDao.confirmDelete(queueId: queueId, uuid: uuid);
    }
  }

  /// Item recusado fica com [reason] (e [snapshot], se há o que comparar) e
  /// o peek passa a pulá-lo. Sem linha (produto excluído durante o POST,
  /// DELETE recusado) não há onde marcar: a entrada sai da fila.
  Future<void> _rejectCatalog(
    int queueId,
    CatalogEntity entity,
    String uuid,
    String reason,
    Map<String, Object?>? snapshot,
  ) async {
    final marked = await _catalogDao(entity)
        .markConflict(uuid, snapshot, reason: reason);
    if (marked == 0) await _catalogQueueDao.remove(queueId);
  }

  /// Registro do servidor (formato da API) que já usa o CNPJ/sku do payload
  /// recusado pelo 409, fora o próprio [uuid]; null se não achou (vira
  /// "Erro"). Falha de rede para o envio.
  Future<Map<String, Object?>?> _findDuplicate(
    CatalogEntity entity,
    String uuid,
    Map<String, Object?> entry,
  ) async {
    final payload = entry[CatalogSyncQueueTable.payload]! as Map;
    try {
      switch (entity) {
        case CatalogEntity.customer:
          final document = payload['document'] as String?;
          if (document == null) return null;
          final found = await _customersApi.list(document: document);
          return found.data
              .where((customer) => customer.uuid != uuid)
              .firstOrNull
              ?.toMap();
        case CatalogEntity.product:
          final sku = (payload['sku'] as String?)?.toLowerCase();
          if (sku == null) return null;
          // shortcut: só a 1ª página da busca; sku exato com muitos parecidos
          // pode ficar de fora e virar "Erro". Paginar se acontecer.
          final found = await _productsApi.list(search: sku);
          return found.data
              .where(
                (product) =>
                    product.sku.toLowerCase() == sku && product.uuid != uuid,
              )
              .firstOrNull
              ?.toMap();
      }
    } on ApiException catch (error) {
      if (error.isNetworkError) rethrow;
      return null;
    }
  }

  CatalogEntityDao _catalogDao(CatalogEntity entity) => switch (entity) {
    CatalogEntity.customer => _customersDao,
    CatalogEntity.product => _productsDao,
  };

  /// Processa a fila de pedidos de [ownerUserUuid] em ordem; cada item sai só depois do
  /// 2xx e então chama [onSent]. 401 e falha de rede param tudo e deixam o item
  /// intacto. 409 E35 vira conflito com a versão do servidor; recusa (422,
  /// 409 E34, 404) vira "Erro" com o motivo; 404 na exclusão = já excluído,
  /// apaga o local; outros erros (5xx...) só tiram aquele pedido deste
  /// envio. O primeiro erro que não é E35 é relançado no fim.
  /// [canContinue] é conferido antes de cada item: troca de usuário ou
  /// sessão sem sync para a fila sem enviar nada em nome do anterior.
  /// Pedido que aponta para cliente/produto ainda com uuid provisório
  /// ([LocalUuid]) fica pendente, sem marcar, até o catálogo confirmar ou o
  /// usuário resolver o conflito/erro do cadastro; cadastro sumido = "Erro".
  Future<void> _runOrders(
    String ownerUserUuid, {
    required bool Function() canContinue,
    Future<void> Function()? onSent,
  }) async {
    final failedOrders = <int>{};
    ApiException? firstFailure;

    while (canContinue()) {
      final entry = await _queueDao.peek(
        ownerUserUuid,
        skipOrders: failedOrders,
      );
      if (entry == null) break;

      final queueId = entry[SyncQueueTable.id]! as int;
      final localId = entry[SyncQueueTable.orderLocalId]! as int;
      final payload = entry[SyncQueueTable.payload]! as Map<String, dynamic>;
      if (_hasLocalRefs(payload)) {
        final reason = await _missingLocalRefReason(payload);
        if (reason == null) {
          failedOrders.add(localId);
        } else {
          await _ordersDao.markConflict(
            localId,
            null,
            ownerUserUuid: ownerUserUuid,
            reason: reason,
          );
        }
        continue;
      }
      final operation = SyncOperation.values.byName(
        entry[SyncQueueTable.operation]! as String,
      );
      // Marca antes de ler: exclusão a partir daqui vai para a fila.
      final isCreate = operation == SyncOperation.create;
      if (isCreate) _ordersDao.markSendingCreate(localId);

      try {
        final row = await _ordersDao.findByLocalId(
          localId,
          ownerUserUuid: ownerUserUuid,
        );
        // Excluído entre o peek e a leitura: fila saiu junto, nada a enviar.
        if (row == null) continue;
        final order = Order.fromRow(row);
        try {
          await _send(
            ownerUserUuid: ownerUserUuid,
            queueId: queueId,
            order: order,
            operation: operation,
            payload: payload,
          );
          await onSent?.call();
        } on ApiException catch (error) {
          if (error.isNetworkError ||
              error.status == ApiConstants.unauthorizedStatus) {
            rethrow;
          }
          if (operation == SyncOperation.delete &&
              error.status == HttpStatus.notFound) {
            await _ordersDao.delete(localId, ownerUserUuid: ownerUserUuid);
            await onSent?.call();
            continue;
          }
          // Conflito marcado: o peek passa a pular o pedido até o usuário resolver.
          if (error.status == ApiConstants.conflictStatus &&
              await _markIfStale(order, ownerUserUuid)) {
            continue;
          }
          firstFailure ??= error;
          if (error.status == ApiConstants.conflictStatus ||
              error.status == ApiConstants.validationStatus ||
              error.status == HttpStatus.notFound) {
            // Sem snapshot = "Erro": não há versão para comparar.
            await _ordersDao.markConflict(
              localId,
              null,
              ownerUserUuid: ownerUserUuid,
              reason: error.status == HttpStatus.notFound
                  ? goneMessage
                  : ApiFieldNames.translate(error.message),
            );
            continue;
          }
          failedOrders.add(localId);
        }
      } finally {
        if (isCreate) _ordersDao.unmarkSendingCreate(localId);
      }
    }

    if (firstFailure != null) throw firstFailure;
  }

  static List<String> _customerUuids(Map<String, dynamic> payload) => [
    if (payload['customer_uuid'] case final String uuid) uuid,
  ];

  static List<String> _productUuids(Map<String, dynamic> payload) => [
    if (payload['items'] case final List<dynamic> items)
      for (final item in items)
        if (item case {'product_uuid': final String uuid}) uuid,
  ];

  static bool _hasLocalRefs(Map<String, dynamic> payload) => [
    ..._customerUuids(payload),
    ..._productUuids(payload),
  ].any(LocalUuid.isLocal);

  /// Motivo do "Erro" se algum cliente/produto provisório do [payload] não
  /// existe mais no cache; null = espera o catálogo (pendente, em conflito
  /// ou em erro).
  Future<String?> _missingLocalRefReason(Map<String, dynamic> payload) async {
    for (final uuid in _customerUuids(payload).where(LocalUuid.isLocal)) {
      if (await _customersDao.findByUuid(uuid) == null) {
        return customerGoneMessage;
      }
    }
    final productUuids = _productUuids(payload)
        .where(LocalUuid.isLocal)
        .toSet();
    if (productUuids.isEmpty) return null;
    final rows = await _productsDao.fetchByUuids(productUuids);
    return rows.length < productUuids.length ? productGoneMessage : null;
  }

  /// Faz a chamada da [operation] e grava a resposta do servidor no pedido.
  /// A `version` sai da linha do pedido, não do payload da fila: depois de
  /// "Manter a minha" ela é a do servidor.
  Future<void> _send({
    required String ownerUserUuid,
    required int queueId,
    required Order order,
    required SyncOperation operation,
    required Map<String, dynamic> payload,
  }) async {
    final localId = order.localId!;
    final versioned = {...payload, 'version': order.version};
    final Order saved;
    switch (operation) {
      case SyncOperation.delete:
        await _api.delete(order.serverUuid!, order.version!);
        // Fila do pedido sai junto (ON DELETE CASCADE).
        await _ordersDao.delete(localId, ownerUserUuid: ownerUserUuid);
        return;
      case SyncOperation.create:
        saved = await _api.create(payload);
      case SyncOperation.update:
        saved = await _api.update(order.serverUuid!, versioned);
      case SyncOperation.status:
        saved = await _api.patchStatus(order.serverUuid!, versioned);
    }
    await _ordersDao.confirmSync(
      queueId: queueId,
      localId: localId,
      sentPayload: payload,
      serverValues: saved.toRow(),
    );
  }

  /// O envelope do 409 não traz o código: E35 (versão desatualizada) é
  /// confirmado comparando a versão do servidor; igual = E34.
  Future<bool> _markIfStale(Order order, String ownerUserUuid) async {
    final serverUuid = order.serverUuid;
    if (serverUuid == null) return false;
    final serverOrder = await _api.get(serverUuid);
    if (serverOrder.version == order.version) return false;
    await _ordersDao.markConflict(
      order.localId!,
      serverOrder.toMap(),
      ownerUserUuid: ownerUserUuid,
    );
    return true;
  }
}

final syncServiceProvider = Provider<SyncService>(
  (ref) => SyncService(
    ref.watch(ordersDaoProvider),
    ref.watch(syncQueueDaoProvider),
    ref.watch(ordersApiProvider),
    ref.watch(catalogSyncQueueDaoProvider),
    ref.watch(customersDaoProvider),
    ref.watch(productsDaoProvider),
    ref.watch(customersApiProvider),
    ref.watch(productsApiProvider),
  ),
);
