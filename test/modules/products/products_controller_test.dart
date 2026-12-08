import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/models/product_unit.dart';
import 'package:field_orders/modules/products/products_controller.dart';
import 'package:field_orders/modules/products/products_repository.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:field_orders/shared/session/session_status.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockProductsRepository extends Mock implements ProductsRepository {}

class MockConnectivityService extends Mock implements ConnectivityService {}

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

void main() {
  final coffee = Product(
    uuid: 'product-1',
    sku: 'CAF-500',
    name: 'Café Torrado 500g',
    unit: ProductUnit.un,
    price: 18.90,
    isActive: true,
    createdAt: DateTime.utc(2026, 12, 3),
  );

  late MockProductsRepository repository;
  late MockConnectivityService connectivity;
  late ProviderContainer container;

  setUp(() {
    registerFallbackValue(coffee);
    repository = MockProductsRepository();
    connectivity = MockConnectivityService();
    container = ProviderContainer(
      overrides: [
        productsRepositoryProvider.overrideWithValue(repository),
        connectivityServiceProvider.overrideWithValue(connectivity),
        sessionControllerProvider.overrideWith(_SignedInSession.new),
      ],
    );
    container.listen(productsControllerProvider, (_, _) {});
  });
  tearDown(() => container.dispose());

  ProductsController controller() =>
      container.read(productsControllerProvider.notifier);

  test('filtro ativo vai para a API e para o cache', () async {
    when(connectivity.isOnline).thenAnswer((_) async => true);
    when(() => repository.refresh(page: 1, search: '', isActive: false))
        .thenAnswer((_) async => false);
    when(() => repository.fetchPage(page: 1, search: '', isActive: false))
        .thenAnswer((_) async => []);

    await controller().fetchPage(1, onRefreshError: (_) {}, isActive: false);

    verifyInOrder([
      () => repository.refresh(page: 1, search: '', isActive: false),
      () => repository.fetchPage(page: 1, search: '', isActive: false),
    ]);
  });

  for (final isOnline in [true, false]) {
    test('setActive salva o produto alterado (online: $isOnline)', () async {
      when(connectivity.isOnline).thenAnswer((_) async => isOnline);
      when(
        () => repository.save(
          any(),
          isNew: false,
          isOnline: isOnline,
          ownerUserUuid: 'user-1',
        ),
      ).thenAnswer((_) async => null);

      expect(await controller().setActive(coffee, false), isNull);

      final saved =
          verify(
                () => repository.save(
                  captureAny(),
                  isNew: false,
                  isOnline: isOnline,
                  ownerUserUuid: 'user-1',
                ),
              ).captured.single
              as Product;
      expect(saved.isActive, isFalse);
      expect(saved.uuid, coffee.uuid);
    });
  }
}
