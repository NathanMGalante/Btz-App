import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:field_orders/modules/customers/customers_api.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/shared/database/customers_dao.dart';
import 'package:field_orders/shared/database/database_providers.dart';
import 'package:field_orders/shared/models/catalog_operation.dart';
import 'package:field_orders/shared/models/local_uuid.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/network/api_constants.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/utils/api_field_names.dart';

/// Lista sempre do cache SQLite; cadastro e edição gravam local, entram na
/// fila do catálogo e avisam [localChanges] (o sync envia se online).
class CustomersRepository {
  CustomersRepository(this._dao, this._api);

  final CustomersDao _dao;
  final CustomersApi _api;
  final _localChanges = StreamController<void>.broadcast();

  /// Emite a cada alteração local da fila; o sync escuta para enviar na hora.
  Stream<void> get localChanges => _localChanges.stream;

  void dispose() => _localChanges.close();

  /// [page] começa em 1; [isUnsyncedOnly] para o chip "Não sincronizados".
  Future<List<Customer>> fetchPage({
    required int page,
    String? search,
    bool isUnsyncedOnly = false,
  }) async {
    final rows = await _dao.fetchPage(
      limit: ApiConstants.defaultPageSize,
      offset: (page - 1) * ApiConstants.defaultPageSize,
      search: search,
      isUnsyncedOnly: isUnsyncedOnly,
    );
    return rows.map(Customer.fromMap).toList();
  }

  /// Cliente do cache, ou null se não existe mais. Uuid provisório que o sync
  /// já trocou pelo do servidor: acha pelo [document] (CNPJ).
  // shortcut: supõe CNPJ único no cache; se repetir, gravar o par temp→servidor.
  Future<Customer?> findByUuid(String uuid, {String? document}) async {
    final row =
        await _dao.findByUuid(uuid) ??
        (document != null && LocalUuid.isLocal(uuid)
            ? await _dao.findByDocument(document)
            : null);
    return row == null ? null : Customer.fromMap(row);
  }

  /// Baixa a [page] do servidor para o cache. Retorna se há próxima página.
  Future<bool> refresh({required int page, String? search}) async {
    final response = await _api.list(page: page, search: search);
    await _dao.upsertAll(
      response.data.map((customer) => customer.toMap()).toList(),
    );
    return response.meta?.hasNextPage ?? false;
  }

  /// Cria ([isNew]) ou edita. Retorna erros por campo (chave = campo da API)
  /// ou null se salvou. [isOnline] com item já sincronizado: chama a API e
  /// grava o retorno como synced; recusa (409/422) não grava nada; sem
  /// resposta do servidor cai no caminho offline. Offline: CNPJ repetido no
  /// cache é erro; senão grava pendente na fila.
  Future<Map<String, String>?> save(
    Customer customer, {
    required bool isNew,
    required bool isOnline,
    required String ownerUserUuid,
  }) async {
    // Pendente ou recusado tem fila: a edição segue nela, na ordem.
    if (isOnline && (isNew || customer.syncStatus == SyncStatus.synced)) {
      try {
        final saved = await (isNew
            ? _api.create(customer.toPayload())
            : _api.update(customer.uuid, customer.toPayload()));
        await _dao.upsertAll([saved.toMap()]);
        return null;
      } on ApiException catch (error) {
        if (error.status == 409 || error.status == 422) {
          final errors = error.errors;
          return errors == null || errors.isEmpty
              ? {'document': ApiFieldNames.translate(error.message)}
              : ApiFieldNames.translateErrors(errors);
        }
        if (!error.isNetworkError) rethrow;
      }
    }
    final digits = customer.document.replaceAll(RegExp(r'\D'), '');
    if (await _dao.hasDocument(digits, exceptUuid: customer.uuid)) {
      return {'document': duplicateDocumentMessage};
    }
    await (isNew
        ? create(customer, ownerUserUuid: ownerUserUuid)
        : update(customer, ownerUserUuid: ownerUserUuid));
    return null;
  }

  static const duplicateDocumentMessage = 'Já existe um cliente com este CNPJ.';

  /// Grava o cliente novo como pendente; retorna o uuid provisório
  /// (`local-…`), trocado pelo do servidor no sync.
  Future<String> create(
    Customer customer, {
    required String ownerUserUuid,
  }) async {
    final uuid = await _dao.saveLocal(
      ownerUserUuid: ownerUserUuid,
      row: customer.toMap(),
      operation: CatalogOperation.create,
      payload: customer.toPayload(),
    );
    _localChanges.add(null);
    return uuid;
  }

  /// "Usar o do servidor" no conflito/erro: descarta a alteração local e a
  /// fila. Create em conflito vira o cliente que já tem o CNPJ (pedidos
  /// pendentes passam a usá-lo e saem no próximo sync); edição volta ao
  /// cliente do servidor (GET; 404 sobe como [ApiException]).
  Future<void> useServerVersion(Customer customer) async {
    final server = LocalUuid.isLocal(customer.uuid)
        ? customer.serverSnapshot ??
              (throw StateError('Cliente ${customer.uuid} sem snapshot'))
        : await _api.get(customer.uuid);
    await _dao.useServer(uuid: customer.uuid, serverRow: server.toMap());
    _localChanges.add(null);
  }

  /// Grava a edição como pendente ("Editar e reenviar"). Cliente em
  /// conflito/erro sai dele e é reenviado com estes dados.
  Future<void> update(
    Customer customer, {
    required String ownerUserUuid,
  }) async {
    await _dao.saveLocal(
      ownerUserUuid: ownerUserUuid,
      row: customer.toMap(),
      operation: CatalogOperation.update,
      payload: customer.toPayload(),
    );
    _localChanges.add(null);
  }
}

final customersRepositoryProvider = Provider<CustomersRepository>((ref) {
  final repository = CustomersRepository(
    ref.watch(customersDaoProvider),
    ref.watch(customersApiProvider),
  );
  ref.onDispose(repository.dispose);
  return repository;
});
