import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';
import 'package:field_orders/shared/utils/validators.dart';

class CustomersController extends Notifier<String> {
  @override
  String build() => '';

  CustomersRepository get _repository => ref.read(customersRepositoryProvider);

  void setSearch(String search) => state = search;

  Future<List<Customer>> fetchPage(
    int page, {
    required void Function(String message) onRefreshError,
    bool isUnsyncedOnly = false,
    String? uf,
  }) async {
    final document = isDocumentSearch(state) ? state : null;
    final search = document == null ? state : null;
    if (!isUnsyncedOnly &&
        await ref.read(connectivityServiceProvider).isOnline()) {
      try {
        await _repository.refresh(
          page: page,
          search: search,
          state: uf,
          document: document,
        );
      } on ApiException catch (error) {
        onRefreshError(error.message);
      }
    }
    return _repository.fetchPage(
      page: page,
      search: search,
      state: uf,
      document: document,
      isUnsyncedOnly: isUnsyncedOnly,
    );
  }

  static bool isDocumentSearch(String text) =>
      RegExp(r'^[\d./-]+$').hasMatch(text.trim()) &&
      text.replaceAll(RegExp(r'\D'), '').length == Validators.cnpjLength;

  Future<Map<String, String>?> save(
    Customer customer, {
    required bool isNew,
  }) async {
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
