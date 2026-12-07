import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';

/// Lista com busca (estado = texto buscado) e cadastro/edição offline-first.
class CustomersController extends Notifier<String> {
  @override
  String build() => '';

  CustomersRepository get _repository => ref.read(customersRepositoryProvider);

  void setSearch(String search) => state = search;

  /// Online, baixa a página do servidor antes de ler o cache. Falha do
  /// servidor vai para [onRefreshError] e a lista segue com o cache.
  /// [isUnsyncedOnly] lê só o cache: os não sincronizados não vêm da API.
  Future<List<Customer>> fetchPage(
    int page, {
    required void Function(String message) onRefreshError,
    bool isUnsyncedOnly = false,
  }) async {
    if (!isUnsyncedOnly &&
        await ref.read(connectivityServiceProvider).isOnline()) {
      try {
        await _repository.refresh(page: page, search: state);
      } on ApiException catch (error) {
        onRefreshError(error.message);
      }
    }
    return _repository.fetchPage(
      page: page,
      search: state,
      isUnsyncedOnly: isUnsyncedOnly,
    );
  }

  /// Cria ([isNew]) ou edita: online na API, offline no aparelho (o sync
  /// envia depois). Retorna erros por campo (chave = campo da API, ex.:
  /// `document`) para o formulário, ou null se salvou.
  Future<Map<String, String>?> save(
    Customer customer, {
    required bool isNew,
  }) async {
    // Lê tudo do ref antes do await: o form pode descartar o controller.
    final repository = _repository;
    final ownerUserUuid = ref.read(sessionControllerProvider).user!.uuid;
    final isOnline = await ref.read(connectivityServiceProvider).isOnline();
    return repository.save(
      customer,
      isNew: isNew,
      isOnline: isOnline,
      ownerUserUuid: ownerUserUuid,
    );
  }
}

final customersControllerProvider =
    NotifierProvider.autoDispose<CustomersController, String>(
      CustomersController.new,
    );
