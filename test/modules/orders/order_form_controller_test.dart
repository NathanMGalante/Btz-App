import 'package:field_orders/shared/session/session_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/modules/auth/models/user.dart';
import 'package:field_orders/modules/auth/models/user_type.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/models/order_item.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_status.dart';
import 'package:field_orders/modules/orders/order_form_controller.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/models/product_unit.dart';
import 'package:field_orders/modules/products/products_repository.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:field_orders/shared/utils/validators.dart';

class MockOrdersRepository extends Mock implements OrdersRepository {}

class MockProductsRepository extends Mock implements ProductsRepository {}

class MockCustomersRepository extends Mock implements CustomersRepository {}

class FakeSessionController extends SessionController {
  FakeSessionController(this.initial);

  final SessionState initial;

  @override
  SessionState build() => initial;
}

void main() {
  final user = User(
    uuid: 'user-1',
    name: 'Bia',
    email: 'bia@example.com',
    type: UserType.seller,
    createdAt: DateTime(2026, 12, 2),
  );
  final customer = Customer(
    uuid: 'customer-1',
    name: 'Mercado Bom Preço',
    document: '12345678000190',
    createdAt: DateTime(2026, 12, 2),
  );
  final coffee = Product(
    uuid: 'product-1',
    sku: 'CAF-500',
    name: 'Café 500 g',
    unit: ProductUnit.un,
    price: 16.95,
    isActive: true,
    createdAt: DateTime(2026, 12, 2),
  );

  const OrderFormArgs newOrder = (order: null, customer: null, repeat: null);

  late MockOrdersRepository repository;
  late MockProductsRepository products;
  late MockCustomersRepository customers;
  late ProviderContainer container;

  setUpAll(() {
    registerFallbackValue(user);
    registerFallbackValue(customer);
    registerFallbackValue(<OrderItem>[]);
  });

  setUp(() {
    repository = MockOrdersRepository();
    products = MockProductsRepository();
    customers = MockCustomersRepository();
    container = ProviderContainer(
      overrides: [
        sessionControllerProvider.overrideWith(
          () => FakeSessionController(
            SessionState(status: SessionStatus.authenticated, user: user),
          ),
        ),
        ordersRepositoryProvider.overrideWithValue(repository),
        productsRepositoryProvider.overrideWithValue(products),
        customersRepositoryProvider.overrideWithValue(customers),
      ],
    );
    addTearDown(container.dispose);
  });

  OrderFormController listenForm() {
    container.listen(orderFormControllerProvider(newOrder), (_, _) {});
    return container.read(orderFormControllerProvider(newOrder).notifier);
  }

  test('mesmo produto duas vezes soma a quantidade e o total', () {
    final controller = listenForm()
      ..addProduct(coffee)
      ..addProduct(coffee);

    final items = container.read(orderFormControllerProvider(newOrder)).items;
    expect(items.single.quantity, 2);
    expect(controller.total, 33.9);
  });

  test('mesmo produto não passa de 9999 e mostra o erro', () {
    listenForm()
      ..addProduct(coffee)
      ..changeQuantity(0, Validators.quantityMax)
      ..addProduct(coffee);

    final form = container.read(orderFormControllerProvider(newOrder));
    expect(form.items.single.quantity, Validators.quantityMax);
    expect(form.error, OrderFormController.maxQuantityMessage);
  });

  test('não passa de 100 itens e mostra o erro', () {
    final controller = listenForm();
    for (var i = 0; i <= Validators.orderItemsMax; i++) {
      controller.addProduct(
        Product(
          uuid: 'product-$i',
          sku: 'SKU-$i',
          name: 'Produto $i',
          unit: ProductUnit.un,
          price: 1.00,
          isActive: true,
          createdAt: DateTime(2026, 12, 2),
        ),
      );
    }

    final form = container.read(orderFormControllerProvider(newOrder));
    expect(form.items, hasLength(Validators.orderItemsMax));
    expect(form.error, OrderFormController.maxItemsMessage);
  });

  test('erro de 100 itens some ao remover um item', () {
    final controller = listenForm();
    for (var i = 0; i <= Validators.orderItemsMax; i++) {
      controller.addProduct(
        Product(
          uuid: 'product-$i',
          sku: 'SKU-$i',
          name: 'Produto $i',
          unit: ProductUnit.un,
          price: 1.00,
          isActive: true,
          createdAt: DateTime(2026, 12, 2),
        ),
      );
    }
    controller.removeItem(0);
    expect(container.read(orderFormControllerProvider(newOrder)).error, isNull);
  });

  test('erro de quantidade máxima some ao baixar a quantidade', () {
    listenForm()
      ..addProduct(coffee)
      ..changeQuantity(0, Validators.quantityMax)
      ..addProduct(coffee)
      ..changeQuantity(0, 10);

    expect(container.read(orderFormControllerProvider(newOrder)).error, isNull);
  });

  test('sem cliente não salva e mostra o erro', () async {
    final controller = listenForm()..addProduct(coffee);

    expect(await controller.save('', shouldSend: false), isFalse);
    expect(
      container.read(orderFormControllerProvider(newOrder)).error,
      OrderFormController.missingFieldsMessage,
    );
    verifyZeroInteractions(repository);
  });

  test('erro de campos faltando some quando cliente e item chegam', () async {
    final controller = listenForm();
    await controller.save('', shouldSend: false);
    controller.selectCustomer(customer);
    expect(
      container.read(orderFormControllerProvider(newOrder)).error,
      OrderFormController.missingFieldsMessage,
    );

    controller.addProduct(coffee);
    expect(container.read(orderFormControllerProvider(newOrder)).error, isNull);
  });

  test('novo pedido grava no repositório com observação aparada', () async {
    when(
      () => repository.create(
        user: any(named: 'user'),
        customer: any(named: 'customer'),
        notes: any(named: 'notes'),
        items: any(named: 'items'),
      ),
    ).thenAnswer((_) async => 1);
    final controller = listenForm()
      ..selectCustomer(customer)
      ..addProduct(coffee);

    expect(
      await controller.save('  entregar cedo  ', shouldSend: false),
      isTrue,
    );

    final items =
        verify(
              () => repository.create(
                user: user,
                customer: customer,
                notes: 'entregar cedo',
                items: captureAny(named: 'items'),
              ),
            ).captured.single
            as List<OrderItem>;
    expect(items.single.productUuid, coffee.uuid);
    expect(
      container.read(orderFormControllerProvider(newOrder)).isSaving,
      isFalse,
    );
  });

  test('uuid provisório trocado pelo sync com a tela aberta: grava o do '
      'servidor', () async {
    final localCustomer = Customer(
      uuid: 'local-c',
      name: customer.name,
      document: customer.document,
      createdAt: customer.createdAt,
    );
    final localCoffee = Product(
      uuid: 'local-p',
      sku: coffee.sku,
      name: coffee.name,
      unit: coffee.unit,
      price: coffee.price,
      isActive: true,
      createdAt: coffee.createdAt,
    );
    when(() => customers.findByUuid('local-c', document: customer.document))
        .thenAnswer((_) async => customer);
    when(() => products.findByUuid('local-p', sku: coffee.sku))
        .thenAnswer((_) async => coffee);
    when(
      () => repository.create(
        user: any(named: 'user'),
        customer: any(named: 'customer'),
        notes: any(named: 'notes'),
        items: any(named: 'items'),
      ),
    ).thenAnswer((_) async => 1);
    final controller = listenForm()
      ..selectCustomer(localCustomer)
      ..addProduct(localCoffee);

    expect(await controller.save('', shouldSend: false), isTrue);

    final items =
        verify(
              () => repository.create(
                user: user,
                customer: customer,
                notes: null,
                items: captureAny(named: 'items'),
              ),
            ).captured.single
            as List<OrderItem>;
    expect(items.single.productUuid, coffee.uuid);
    expect(items.single.quantity, 1);
  });

  test('cliente vindo do hub já entra preenchido no pedido novo', () {
    final OrderFormArgs args = (order: null, customer: customer, repeat: null);
    container.listen(orderFormControllerProvider(args), (_, _) {});

    expect(
      container.read(orderFormControllerProvider(args)).customer,
      customer,
    );
    expect(
      container.read(orderFormControllerProvider(args).notifier).customerName,
      customer.name,
    );
  });

  test('edição usa o preço atual e marca o que mudou ou sumiu', () async {
    final draft = Order(
      localId: 1,
      status: OrderStatus.draft,
      customerUuid: customer.uuid,
      customerName: customer.name,
      total: 40.00,
      createdAt: DateTime(2026, 12, 2),
      updatedAt: DateTime(2026, 12, 2),
      items: const [
        OrderItem(
          productUuid: 'product-1',
          productName: 'Café 500 g',
          quantity: 2,
          unitPrice: 15.00,
          position: 1,
        ),
        OrderItem(
          productUuid: 'gone',
          productName: 'Produto removido',
          quantity: 1,
          unitPrice: 10.00,
          position: 2,
        ),
      ],
    );
    when(() => products.findByUuids({'product-1', 'gone'}))
        .thenAnswer((_) async => {coffee.uuid: coffee});
    final OrderFormArgs args = (order: draft, customer: null, repeat: null);
    container.listen(orderFormControllerProvider(args), (_, _) {});
    final controller = container.read(
      orderFormControllerProvider(args).notifier,
    );
    await pumpEventQueue();

    final form = container.read(orderFormControllerProvider(args));
    expect(form.items.first.unitPrice, 16.95);
    expect(form.items.last.unitPrice, 10);
    expect(form.previousPrices, {'product-1': 15});
    expect(form.unavailableProducts, {'gone'});
    expect(controller.total, 43.9);
  });

  test(
    'repetir copia cliente e itens com preço atual; indisponível sai',
    () async {
      final original = Order(
        localId: 1,
        status: OrderStatus.sent,
        customerUuid: customer.uuid,
        customerName: customer.name,
        notes: 'Entregar cedo',
        total: 40.00,
        createdAt: DateTime(2026, 12, 2),
        updatedAt: DateTime(2026, 12, 2),
        items: const [
          OrderItem(
            productUuid: 'gone',
            productName: 'Produto removido',
            quantity: 1,
            unitPrice: 10.00,
            position: 1,
          ),
          OrderItem(
            productUuid: 'product-1',
            productName: 'Café 500 g',
            quantity: 3,
            unitPrice: 15.00,
            position: 2,
          ),
        ],
      );
      when(() => products.findByUuids({'gone', 'product-1'}))
          .thenAnswer((_) async => {coffee.uuid: coffee});
      when(() => customers.findByUuid(customer.uuid))
          .thenAnswer((_) async => customer);
      final OrderFormArgs args = (
        order: null,
        customer: null,
        repeat: original,
      );
      container.listen(orderFormControllerProvider(args), (_, _) {});
      await pumpEventQueue();

      final form = container.read(orderFormControllerProvider(args));
      expect(form.customer, customer);
      expect(form.items.single.productUuid, 'product-1');
      expect(form.items.single.quantity, 3);
      expect(form.items.single.unitPrice, 16.95);
      expect(form.items.single.position, 1);
      expect(form.skippedProducts, 1);
      expect(
        container.read(orderFormControllerProvider(args).notifier).order,
        isNull,
      );
    },
  );
}
