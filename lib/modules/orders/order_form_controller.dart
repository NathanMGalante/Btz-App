import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:field_orders/modules/customers/customers_repository.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/orders/models/order_item.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/models/order_rule_exception.dart';
import 'package:field_orders/modules/orders/order_form_state.dart';
import 'package:field_orders/modules/orders/orders_repository.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/products_repository.dart';
import 'package:field_orders/shared/models/local_uuid.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/utils/validators.dart';

/// Abertura do formulário: [order] nulo = novo pedido (na edição, vem com os
/// itens); [customer] já preenche o cliente do pedido novo; [repeat] é o
/// pedido cujo cliente e itens o pedido novo copia.
typedef OrderFormArgs = ({Order? order, Customer? customer, Order? repeat});

/// Criar ou editar pedido (só rascunho). Salva no SQLite e entra na fila;
/// o sync envia sozinho pelo `localChanges`.
class OrderFormController extends Notifier<OrderFormState> {
  OrderFormController(OrderFormArgs args)
    : order = args.order,
      _initialCustomer = args.customer,
      _repeat = args.repeat;

  final Order? order;
  final Customer? _initialCustomer;
  final Order? _repeat;

  /// Sku dos produtos vistos no formulário, por uuid: acha o do servidor se o
  /// sync trocou o provisório com a tela aberta.
  final _skus = <String, String>{};

  static const missingFieldsMessage =
      'Escolha o cliente e adicione ao menos um item.';
  static const maxItemsMessage =
      'O pedido aceita no máximo ${Validators.orderItemsMax} itens.';
  static const maxQuantityMessage =
      'A quantidade máxima por item é ${Validators.quantityMax}.';

  @override
  OrderFormState build() {
    if (order != null) Future.microtask(_applyCurrentPrices);
    if (_repeat != null) Future.microtask(_copyRepeated);
    return OrderFormState(
      customer: _initialCustomer,
      items: [...?order?.items],
    );
  }

  String? get customerName => state.customer?.name ?? order?.customerName;

  num get total => Order.totalOf(state.items);

  /// Página de clientes do cache local para o picker (funciona offline).
  Future<List<Customer>> fetchCustomers(int page, String search) => ref
      .read(customersRepositoryProvider)
      .fetchPage(page: page, search: search);

  /// Página de produtos do cache local para o picker; inativo não entra
  /// em pedido novo.
  Future<List<Product>> fetchProducts(int page, String search) => ref
      .read(productsRepositoryProvider)
      .fetchPage(page: page, search: search, isActiveOnly: true);

  /// Edição: troca o preço gravado pelo atual do cache, como o PUT fará,
  /// e marca o que mudou ou não está mais disponível.
  Future<void> _applyCurrentPrices() async {
    final products = await ref.read(productsRepositoryProvider).findByUuids({
      for (final item in order!.items) item.productUuid,
    });
    if (!ref.mounted) return;
    _rememberSkus(products.values);
    final previousPrices = <String, num>{};
    final unavailable = <String>{};
    // Parte dos itens atuais: o usuário pode ter mexido enquanto carregava.
    final items = [
      for (final item in state.items)
        switch (products[item.productUuid]) {
          final product? when product.isActive => _repriced(
            item,
            product,
            previousPrices,
          ),
          _ => item,
        },
    ];
    for (final item in order!.items) {
      if (products[item.productUuid]?.isActive != true) {
        unavailable.add(item.productUuid);
      }
    }
    state = state.copyWith(
      items: items,
      previousPrices: previousPrices,
      unavailableProducts: unavailable,
    );
  }

  /// Repetir: mesmo cliente e itens/quantidades do [_repeat] com o preço
  /// atual do cache; produto fora do cache ou inativo fica de fora.
  Future<void> _copyRepeated() async {
    final repeat = _repeat!;
    final products = await ref.read(productsRepositoryProvider).findByUuids({
      for (final item in repeat.items) item.productUuid,
    });
    final customer = await ref
        .read(customersRepositoryProvider)
        .findByUuid(repeat.customerUuid);
    if (!ref.mounted) return;
    _rememberSkus(products.values);
    final items = <OrderItem>[];
    for (final item in repeat.items) {
      final product = products[item.productUuid];
      if (product == null || !product.isActive) continue;
      items.add(
        OrderItem(
          productUuid: product.uuid,
          productName: product.name,
          quantity: item.quantity,
          unitPrice: product.price,
          position: items.length + 1,
        ),
      );
    }
    state = state.copyWith(
      customer: customer,
      items: items,
      skippedProducts: repeat.items.length - items.length,
    );
  }

  void _rememberSkus(Iterable<Product> products) {
    for (final product in products) {
      _skus[product.uuid] = product.sku;
    }
  }

  /// Cliente provisório que o sync já trocou pelo do servidor: o do cache
  /// (por CNPJ). Na edição sem troca de cliente, parte do pedido.
  Future<Customer?> _currentCustomer() async {
    final customer = state.customer;
    final uuid = customer?.uuid ?? order?.customerUuid;
    if (uuid == null || !LocalUuid.isLocal(uuid)) return customer;
    final found = await ref
        .read(customersRepositoryProvider)
        .findByUuid(
          uuid,
          document: customer?.document ?? order?.customerDocument,
        );
    return found ?? customer;
  }

  /// Itens com produto provisório que o sync já trocou: uuid do cache (por
  /// sku). Sem achar, fica o provisório e o sync marca o conflito.
  Future<List<OrderItem>> _currentItems() async {
    final products = ref.read(productsRepositoryProvider);
    return [
      for (final item in state.items)
        if (!LocalUuid.isLocal(item.productUuid))
          item
        else
          switch (await products.findByUuid(
            item.productUuid,
            sku: _skus[item.productUuid],
          )) {
            final product? => OrderItem(
              productUuid: product.uuid,
              productName: item.productName,
              quantity: item.quantity,
              unitPrice: item.unitPrice,
              position: item.position,
            ),
            null => item,
          },
    ];
  }

  /// Item com o preço de [product]; guarda o antigo se mudou.
  OrderItem _repriced(
    OrderItem item,
    Product product,
    Map<String, num> previousPrices,
  ) {
    if (item.unitPrice == product.price) return item;
    previousPrices[item.productUuid] = item.unitPrice;
    return item.copyWith(unitPrice: product.price);
  }

  void selectCustomer(Customer customer) =>
      state = _clearMetRule(state.copyWith(customer: customer));

  /// Regra que voltou a valer sai da tela: campos faltando preenchidos ou
  /// itens alterados depois de bater no limite.
  OrderFormState _clearMetRule(OrderFormState next) =>
      (next.error == missingFieldsMessage &&
              (next.customer ?? order) != null &&
              next.items.isNotEmpty) ||
          next.error == maxItemsMessage ||
          next.error == maxQuantityMessage
      ? next.copyWith(shouldClearError: true)
      : next;

  /// Produto já no pedido soma 1 na quantidade (até o máximo); novo entra no
  /// fim da lista.
  void addProduct(Product product) {
    _rememberSkus([product]);
    final items = [...state.items];
    final index = items.indexWhere((item) => item.productUuid == product.uuid);
    if (index >= 0 && items[index].quantity >= Validators.quantityMax) {
      state = state.copyWith(error: maxQuantityMessage);
      return;
    } else if (index >= 0) {
      items[index] = items[index].copyWith(quantity: items[index].quantity + 1);
    } else if (items.length >= Validators.orderItemsMax) {
      state = state.copyWith(error: maxItemsMessage);
      return;
    } else {
      // A posição final é renumerada pelo repositório ao salvar.
      items.add(
        OrderItem(
          productUuid: product.uuid,
          productName: product.name,
          quantity: 1,
          unitPrice: product.price,
          position: items.length + 1,
        ),
      );
    }
    state = _clearMetRule(state.copyWith(items: items));
  }

  void changeQuantity(int index, int quantity) => state = _clearMetRule(
    state.copyWith(
      items: [...state.items]
        ..[index] = state.items[index].copyWith(quantity: quantity),
    ),
  );

  void removeItem(int index) => state = _clearMetRule(
    state.copyWith(items: [...state.items]..removeAt(index)),
  );

  /// Valida cliente e itens e grava local. [shouldSend] = "Enviar" (grava e manda
  /// como enviado); senão "Salvar rascunho". Retorna se salvou; regra
  /// violada fica em [OrderFormState.error].
  Future<bool> save(String notes, {required bool shouldSend}) async {
    if (customerName == null || state.items.isEmpty) {
      state = state.copyWith(error: missingFieldsMessage);
      return false;
    }
    final user = ref.read(sessionControllerProvider).user!;
    final repository = ref.read(ordersRepositoryProvider);
    final trimmedNotes = notes.trim();
    state = state.copyWith(isSaving: true, shouldClearError: true);
    try {
      final order = this.order;
      final customer = await _currentCustomer();
      final items = await _currentItems();
      if (order == null) {
        await repository.create(
          user: user,
          customer: customer!,
          notes: trimmedNotes.isEmpty ? null : trimmedNotes,
          items: items,
          shouldSend: shouldSend,
        );
      } else {
        await repository.update(
          user: user,
          order: order.copyWith(
            customerUuid: customer?.uuid,
            customerName: customer?.name,
            customerDocument: customer?.document,
            notes: trimmedNotes.isEmpty ? null : trimmedNotes,
            shouldClearNotes: trimmedNotes.isEmpty,
            items: items,
          ),
          shouldSend: shouldSend,
        );
      }
      return true;
    } on OrderRuleException catch (error) {
      state = state.copyWith(error: error.message);
      return false;
    } finally {
      state = state.copyWith(isSaving: false);
    }
  }
}

final orderFormControllerProvider = NotifierProvider.autoDispose
    .family<OrderFormController, OrderFormState, OrderFormArgs>(
      OrderFormController.new,
    );
