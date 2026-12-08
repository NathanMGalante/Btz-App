import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/customers/customers_controller.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/customers/pages/customer_detail_page.dart';
import 'package:field_orders/modules/customers/pages/customer_form_page.dart';
import 'package:field_orders/modules/customers/widgets/customer_card.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/debouncer.dart';
import 'package:field_orders/shared/widgets/app_paged_list.dart';
import 'package:field_orders/shared/widgets/search_field.dart';

/// Aba Clientes: lista do cache SQLite com busca. Online, cada página é
/// baixada do servidor antes de ser lida do cache.
class CustomersPage extends ConsumerStatefulWidget {
  const CustomersPage({super.key});

  @override
  ConsumerState<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends ConsumerState<CustomersPage> {
  late final _pagingController = PagingController<int, Customer>(
    getNextPageKey: AppPagedList.nextPageKey,
    fetchPage: _fetchPage,
  );
  final _debouncer = Debouncer();

  /// Espera da próxima 1ª página: só busca/filtro novos esperam; rolar,
  /// abrir e puxar para atualizar saem na hora.
  Duration _firstPageDelay = Duration.zero;

  /// Chip "Não sincronizados": só o cache, sem chamar a API.
  bool _isUnsyncedOnly = false;

  Future<List<Customer>> _fetchPage(int page) {
    final isUnsyncedOnly = _isUnsyncedOnly;
    Future<List<Customer>> fetch() => ref
        .read(customersControllerProvider.notifier)
        .fetchPage(
          page,
          onRefreshError: _showMessage,
          isUnsyncedOnly: isUnsyncedOnly,
        );
    if (page > 1) return fetch();
    final delay = _firstPageDelay;
    _firstPageDelay = Duration.zero;
    return _debouncer.run(delay, fetch);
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

  /// Nova busca recomeça a lista da primeira página.
  void _onSearch(String value) {
    ref.read(customersControllerProvider.notifier).setSearch(value);
    _firstPageDelay = AppDurations.searchDebounce;
    _pagingController.reload();
  }

  /// Chip muda na hora; a consulta só sai quando os toques param.
  void _onFilter(bool isUnsyncedOnly) {
    setState(() => _isUnsyncedOnly = isUnsyncedOnly);
    _firstPageDelay = AppDurations.filterDebounce;
    _pagingController.reload();
  }

  /// Abre o formulário de novo cliente e recarrega a lista se salvou.
  Future<void> _openForm() async {
    final saved = await Navigator.of(context).push<Customer>(
      MaterialPageRoute(builder: (_) => const CustomerFormPage()),
    );
    if (saved != null) _pagingController.reload();
  }

  /// Abre as informações; cada edição salva lá recarrega a lista.
  Future<void> _openDetail(Customer customer) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => CustomerDetailPage(
            customer: customer,
            onSaved: _pagingController.reload,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    // Terminou um envio da fila: situações mudaram, recarrega.
    ref.listen(syncControllerProvider.select((sync) => sync.isSyncing), (
      wasSyncing,
      isSyncing,
    ) {
      if ((wasSyncing ?? false) && !isSyncing) _pagingController.reload();
    });
    // Mantém o controller (busca) vivo; o formulário aberto daqui usa o mesmo.
    final search = ref.watch(customersControllerProvider).trim();
    // Cadastro salva no aparelho: funciona offline.
    void onCreate() => unawaited(_openForm());
    return Scaffold(
      appBar: AppBar(
        title: const Text('Clientes'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: IconButton.filledTonal(
              tooltip: 'Novo cliente',
              onPressed: onCreate,
              icon: const Icon(Icons.person_add_alt_1),
              visualDensity: VisualDensity.compact,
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
            child: SearchField(
              hint: 'Buscar por razão social',
              onChanged: _onSearch,
              pagingController: _pagingController,
            ),
          ),
          // Mesmos chips da aba Pedidos: "Todos" ou só os não sincronizados.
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
                  selected: !_isUnsyncedOnly,
                  onSelected: (_) => _onFilter(false),
                ),
                ChoiceChip(
                  label: const Text('Não sincronizados'),
                  selected: _isUnsyncedOnly,
                  onSelected: _onFilter,
                ),
              ],
            ),
          ),
          Expanded(
            child: AppPagedList<Customer>(
              controller: _pagingController,
              // Busca sem resultado não oferece cadastro: o cliente pode
              // existir com outro nome.
              emptyTitle: search.isNotEmpty
                  ? "Nada encontrado para '$search'"
                  : _isUnsyncedOnly
                  ? 'Tudo sincronizado.'
                  : 'Nenhum cliente cadastrado',
              emptyMessage: search.isNotEmpty
                  ? 'Confira a busca ou tente outro termo.'
                  : _isUnsyncedOnly
                  ? null
                  : 'Cadastre o primeiro cliente.',
              emptyAction: search.isEmpty && !_isUnsyncedOnly
                  ? FilledButton.icon(
                      onPressed: onCreate,
                      icon: const Icon(Icons.person_add_alt_1),
                      label: const Text('Novo cliente'),
                    )
                  : null,
              onRefresh: () async => _pagingController.reload(),
              itemBuilder: (context, customer) => CustomerCard(
                customer: customer,
                onTap: () => unawaited(_openDetail(customer)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
