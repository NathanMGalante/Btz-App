import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/customers/widgets/customer_card.dart';
import 'package:field_orders/modules/orders/models/order_filter.dart';
import 'package:field_orders/modules/orders/models/order.dart';
import 'package:field_orders/modules/orders/orders_controller.dart';
import 'package:field_orders/modules/orders/pages/order_conflict_page.dart';
import 'package:field_orders/modules/orders/pages/order_detail_page.dart';
import 'package:field_orders/modules/orders/pages/order_form_page.dart';
import 'package:field_orders/modules/orders/widgets/customer_selector.dart';
import 'package:field_orders/modules/orders/widgets/order_card.dart';
import 'package:field_orders/modules/orders/widgets/picker_sheet.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/modules/sync/widgets/sync_pending_bar.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/debouncer.dart';
import 'package:field_orders/shared/widgets/app_paged_list.dart';
import 'package:field_orders/shared/widgets/list_state_views.dart';

/// Aba Pedidos: escolhe o cliente no topo (lembrado por usuário) e lista
/// só os pedidos dele, sempre lidos do SQLite (offline-first), com filtro
/// por status, pendências de envio e "Novo pedido" já com o cliente.
class OrdersPage extends ConsumerStatefulWidget {
  const OrdersPage({super.key});

  @override
  ConsumerState<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends ConsumerState<OrdersPage> {
  late final _pagingController = PagingController<int, Order>(
    getNextPageKey: AppPagedList.nextPageKey,
    fetchPage: _fetchPage,
  );
  final _debouncer = Debouncer();

  /// Até ler a preferência, não sabemos se há cliente salvo.
  bool _isLoadingCustomer = true;

  /// Espera da próxima 1ª página: só filtro novo espera; rolar, abrir e
  /// puxar para atualizar saem na hora.
  Duration _firstPageDelay = Duration.zero;

  Future<List<Order>> _fetchPage(int page) {
    Future<List<Order>> fetch() => ref
        .read(ordersControllerProvider.notifier)
        .fetchPage(page, onRefreshError: _showMessage);
    if (page > 1) return fetch();
    final delay = _firstPageDelay;
    _firstPageDelay = Duration.zero;
    return _debouncer.run(delay, fetch);
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadLastCustomer());
  }

  /// Pré-seleciona o último cliente escolhido pelo usuário. Falha ao ler
  /// a preferência não trava a aba: fica "Selecione um cliente".
  Future<void> _loadLastCustomer() async {
    try {
      await ref.read(ordersControllerProvider.notifier).loadLastCustomer();
    } on Exception catch (error, stack) {
      debugPrint('Falha ao carregar o último cliente: $error\n$stack');
    }
    if (mounted) setState(() => _isLoadingCustomer = false);
  }

  @override
  void dispose() {
    _debouncer.dispose();
    _pagingController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// Picker de clientes do cache (busca + rolagem infinita); escolher
  /// grava a preferência e recomeça a lista.
  Future<void> _pickCustomer() async {
    final customer = await showPickerSheet(
      context,
      PickerSheet<Customer>(
        title: 'Escolher cliente',
        hint: 'Buscar por razão social',
        fetchPage: ref.read(ordersControllerProvider.notifier).fetchCustomers,
        itemBuilder: (context, customer, onTap) =>
            CustomerCard(customer: customer, onTap: onTap),
      ),
    );
    if (customer == null) return;
    await ref.read(ordersControllerProvider.notifier).selectCustomer(customer);
  }

  /// Chip muda na hora; a consulta só sai quando os toques param.
  void _onFilter(OrderFilter? filter) {
    ref.read(ordersControllerProvider.notifier).setStatusFilter(filter);
    _firstPageDelay = AppDurations.filterDebounce;
    _pagingController.reload();
  }

  /// Conflito de versão abre a resolução; senão, o detalhe (o recusado pode
  /// ser editado de lá). Na volta recarrega a lista, porque o pedido pode
  /// ter mudado.
  Future<void> _openOrder(Order order) async {
    final navigator = Navigator.of(context);
    if (order.syncStatus == SyncStatus.conflict) {
      final fullOrder = await ref
          .read(ordersControllerProvider.notifier)
          .findOrder(order.localId!);
      if (fullOrder == null) return;
      await navigator.push(
        MaterialPageRoute<bool>(
          builder: (_) => OrderConflictPage(
            order: fullOrder,
            isDeletion: fullOrder.isPendingDeletion,
          ),
        ),
      );
    } else {
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => OrderDetailPage(localId: order.localId!),
        ),
      );
    }
    _pagingController.reload();
  }

  /// Abre o formulário com o cliente escolhido; recarrega se salvou.
  Future<void> _openNewOrder() async {
    final customer = ref.read(ordersControllerProvider).customer;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => OrderFormPage(customer: customer)),
    );
    if (saved ?? false) _pagingController.reload();
  }

  @override
  Widget build(BuildContext context) {
    // Terminou um envio da fila: situações dos pedidos mudaram, recarrega.
    // Durante a carga da preferência não: leria sem cliente e gravaria
    // uma lista vazia falsa.
    ref.listen(syncControllerProvider.select((sync) => sync.isSyncing), (
      wasSyncing,
      isSyncing,
    ) {
      if (!_isLoadingCustomer && (wasSyncing ?? false) && !isSyncing) {
        _pagingController.reload();
      }
    });
    // Cliente trocado (picker ou "Ver pedidos" do detalhe): recomeça a lista.
    // A carga da preferência não recarrega: a lista ainda nem existe.
    ref.listen(
      ordersControllerProvider.select((orders) => orders.customer?.uuid),
      (previous, next) {
        if (!_isLoadingCustomer && previous != next) {
          _pagingController.reload();
        }
      },
    );

    final orders = ref.watch(ordersControllerProvider);
    final isAdmin = ref.watch(sessionControllerProvider).user?.isAdmin ?? false;
    final customer = orders.customer;
    final statusFilter = orders.statusFilter;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pedidos'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: IconButton.filledTonal(
              tooltip: 'Novo pedido',
              onPressed: () => unawaited(_openNewOrder()),
              icon: const Icon(Icons.add_shopping_cart),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              0,
            ),
            child: Column(
              children: [
                const SyncPendingBar(),
                if (customer != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  CustomerSelector(
                    name: customer.name,
                    document: customer.document,
                    onTap: () => unawaited(_pickCustomer()),
                  ),
                ],
              ],
            ),
          ),
          if (_isLoadingCustomer)
            const Expanded(child: LoadingStateView())
          else if (customer == null)
            Expanded(
              child: EmptyStateView(
                icon: Icons.person_search_outlined,
                title: 'Selecione um cliente para ver os pedidos',
                action: FilledButton.icon(
                  onPressed: () => unawaited(_pickCustomer()),
                  icon: const Icon(Icons.storefront_outlined),
                  label: const Text('Selecionar cliente'),
                ),
              ),
            )
          else ...[
            // Escolha única: "Todos" + um chip por filtro.
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                0,
              ),
              child: Row(
                spacing: AppSpacing.sm,
                children: [
                  ChoiceChip(
                    label: const Text('Todos'),
                    selected: statusFilter == null,
                    onSelected: (_) => _onFilter(null),
                  ),
                  for (final filter in OrderFilter.values)
                    ChoiceChip(
                      label: Text(filter.label),
                      selected: statusFilter == filter,
                      onSelected: (selected) =>
                          _onFilter(selected ? filter : null),
                    ),
                ],
              ),
            ),
            Expanded(
              child: AppPagedList<Order>(
                controller: _pagingController,
                // Com filtro, lista vazia não quer dizer cliente sem pedido.
                emptyTitle: statusFilter == null
                    ? 'Nenhum pedido para este cliente'
                    : 'Nenhum pedido com status ${statusFilter.label}',
                emptyMessage: statusFilter == null
                    ? 'Crie o primeiro pedido deste cliente.'
                    : 'Escolha outro status ou "Todos".',
                emptyAction: statusFilter == null
                    ? FilledButton.icon(
                        onPressed: () => unawaited(_openNewOrder()),
                        icon: const Icon(Icons.add_shopping_cart),
                        label: const Text('Novo pedido'),
                      )
                    : null,
                onRefresh: () async => _pagingController.reload(),
                itemBuilder: (context, order) => OrderCard(
                  order: order,
                  showSeller: isAdmin,
                  onTap: () => unawaited(_openOrder(order)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
