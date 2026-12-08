import 'package:field_orders/shared/session/session_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/customers/customers_controller.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';

class MockCustomersRepository extends Mock implements CustomersRepository {}

class _SignedInSession extends SessionController {
  @override
  SessionState build() => SessionState(
    status: SessionStatus.authenticated,
    user: User(
      uuid: 'user-1',
      name: 'Bia',
      email: 'bia@example.com',
      type: UserType.seller,
      createdAt: DateTime(2026, 12, 2),
    ),
  );
}

class MockConnectivityService extends Mock implements ConnectivityService {}

void main() {
  test('fetch online baixa do servidor antes de ler o cache', () async {
    final repository = MockCustomersRepository();
    final connectivity = MockConnectivityService();
    when(connectivity.isOnline).thenAnswer((_) async => true);
    when(() => repository.refresh(page: 1, search: ''))
        .thenAnswer((_) async => false);
    when(() => repository.fetchPage(page: 1, search: ''))
        .thenAnswer((_) async => []);
    final container = ProviderContainer(
      overrides: [
        customersRepositoryProvider.overrideWithValue(repository),
        connectivityServiceProvider.overrideWithValue(connectivity),
      ],
    );
    addTearDown(container.dispose);
    // A tela observa o controller; sem ouvinte ele seria descartado.
    container.listen(customersControllerProvider, (_, _) {});

    await container
        .read(customersControllerProvider.notifier)
        .fetchPage(1, onRefreshError: (_) {});

    verifyInOrder([
      () => repository.refresh(page: 1, search: ''),
      () => repository.fetchPage(page: 1, search: ''),
    ]);
  });

  test('busca com CNPJ vira filtro document; UF vai junto', () async {
    final repository = MockCustomersRepository();
    final connectivity = MockConnectivityService();
    when(connectivity.isOnline).thenAnswer((_) async => true);
    const cnpj = '11.222.333/0001-81';
    when(() => repository.refresh(page: 1, state: 'SP', document: cnpj))
        .thenAnswer((_) async => false);
    when(() => repository.fetchPage(page: 1, state: 'SP', document: cnpj))
        .thenAnswer((_) async => []);
    final container = ProviderContainer(
      overrides: [
        customersRepositoryProvider.overrideWithValue(repository),
        connectivityServiceProvider.overrideWithValue(connectivity),
      ],
    );
    addTearDown(container.dispose);
    container.listen(customersControllerProvider, (_, _) {});
    final controller = container.read(customersControllerProvider.notifier)
      ..setSearch(cnpj);

    await controller.fetchPage(1, onRefreshError: (_) {}, uf: 'SP');

    verifyInOrder([
      () => repository.refresh(page: 1, state: 'SP', document: cnpj),
      () => repository.fetchPage(page: 1, state: 'SP', document: cnpj),
    ]);
  });

  test('isDocumentSearch: 14 dígitos com ou sem máscara', () {
    expect(CustomersController.isDocumentSearch('11222333000181'), isTrue);
    expect(CustomersController.isDocumentSearch('11.222.333/0001-81'), isTrue);
    expect(
      CustomersController.isDocumentSearch('Loja 11222333000181'),
      isFalse,
    );
    expect(CustomersController.isDocumentSearch('1122233300018'), isFalse);
  });

  test('filtro não sincronizados lê só o cache, sem chamar a API', () async {
    final repository = MockCustomersRepository();
    final connectivity = MockConnectivityService();
    when(connectivity.isOnline).thenAnswer((_) async => true);
    when(() => repository.fetchPage(page: 1, search: '', isUnsyncedOnly: true))
        .thenAnswer((_) async => []);
    final container = ProviderContainer(
      overrides: [
        customersRepositoryProvider.overrideWithValue(repository),
        connectivityServiceProvider.overrideWithValue(connectivity),
      ],
    );
    addTearDown(container.dispose);
    container.listen(customersControllerProvider, (_, _) {});

    await container
        .read(customersControllerProvider.notifier)
        .fetchPage(1, onRefreshError: (_) {}, isUnsyncedOnly: true);

    verify(
      () => repository.fetchPage(page: 1, search: '', isUnsyncedOnly: true),
    ).called(1);
    verifyNever(
      () => repository.refresh(
        page: any(named: 'page'),
        search: any(named: 'search'),
      ),
    );
  });

  test('salvar passa conexão e usuário logado e devolve erros', () async {
    final customer = Customer(
      uuid: '',
      name: 'Mercado Bom Preço Ltda',
      document: '11.222.333/0001-81',
      city: 'São Paulo',
      state: 'SP',
      createdAt: DateTime(2026, 12, 3),
    );
    final repository = MockCustomersRepository();
    final connectivity = MockConnectivityService();
    when(connectivity.isOnline).thenAnswer((_) async => false);
    when(
      () => repository.save(
        customer,
        isNew: true,
        isOnline: false,
        ownerUserUuid: 'user-1',
      ),
    ).thenAnswer((_) async => {'document': 'repetido'});
    final container = ProviderContainer(
      overrides: [
        customersRepositoryProvider.overrideWithValue(repository),
        connectivityServiceProvider.overrideWithValue(connectivity),
        sessionControllerProvider.overrideWith(_SignedInSession.new),
      ],
    );
    addTearDown(container.dispose);
    container.listen(customersControllerProvider, (_, _) {});

    final errors = await container
        .read(customersControllerProvider.notifier)
        .save(customer, isNew: true);

    expect(errors, {'document': 'repetido'});
  });
}
