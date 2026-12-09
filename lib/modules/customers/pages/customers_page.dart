import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/customers/customers_controller.dart';
import 'package:field_orders/modules/customers/models/customer.dart';
import 'package:field_orders/modules/customers/pages/customer_detail_page.dart';
import 'package:field_orders/modules/customers/pages/customer_form_page.dart';
import 'package:field_orders/modules/customers/widgets/customer_card.dart';
import 'package:field_orders/modules/orders/widgets/picker_sheet.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/shared/constants/brazilian_states.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/debouncer.dart';
import 'package:field_orders/shared/widgets/app_paged_list.dart';
import 'package:field_orders/shared/widgets/search_field.dart';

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

  Duration _firstPageDelay = Duration.zero;

  bool _isUnsyncedOnly = false;

  String? _uf;

  Future<List<Customer>> _fetchPage(int page) {
    final isUnsyncedOnly = _isUnsyncedOnly;
    final uf = _uf;
    Future<List<Customer>> fetch() => ref
        .read(customersControllerProvider.notifier)
        .fetchPage(
          page,
          onRefreshError: _showMessage,
          isUnsyncedOnly: isUnsyncedOnly,
          uf: uf,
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

  void _onSearch(String value) {
    ref.read(customersControllerProvider.notifier).setSearch(value);
    _firstPageDelay = AppDurations.searchDebounce;
    _pagingController.reload();
  }

  void _onFilter(bool isUnsyncedOnly) {
    setState(() => _isUnsyncedOnly = isUnsyncedOnly);
    _firstPageDelay = AppDurations.filterDebounce;
    _pagingController.reload();
  }

  void _onUf(String? uf) {
    setState(() => _uf = uf);
    _firstPageDelay = AppDurations.filterDebounce;
    _pagingController.reload();
  }

  Future<void> _pickUf() async {
    final uf = await showPickerSheet(
      context,
      PickerSheet<String>(
        title: 'Filtrar por UF',
        hint: 'Buscar UF',
        fetchPage: (page, search) async => page > 1
            ? const []
            : brazilianStates
                  .where((state) => state.contains(search.trim().toUpperCase()))
                  .toList(),
        itemBuilder: (context, state, onTap) =>
            ListTile(title: Text(state), selected: state == _uf, onTap: onTap),
      ),
    );
    if (uf != null) _onUf(uf);
  }

  Future<void> _openForm() async {
    final saved = await Navigator.of(context).push<Customer>(
      MaterialPageRoute(builder: (_) => const CustomerFormPage()),
    );
    if (saved != null) _pagingController.reload();
  }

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
    ref.listen(syncControllerProvider.select((sync) => sync.isSyncing), (
      wasSyncing,
      isSyncing,
    ) {
      if ((wasSyncing ?? false) && !isSyncing) _pagingController.reload();
    });
    final search = ref.watch(customersControllerProvider).trim();
    final isSyncing = ref.watch(
      syncControllerProvider.select((sync) => sync.isSyncing),
    );
    final uf = _uf;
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
              hint: 'Buscar por razão social ou CNPJ',
              onChanged: _onSearch,
              pagingController: _pagingController,
            ),
          ),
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
                InputChip(
                  label: Text(uf ?? 'UF'),
                  tooltip: 'Filtrar por UF',
                  selected: uf != null,
                  showCheckmark: false,
                  onPressed: () => unawaited(_pickUf()),
                  onDeleted: uf == null ? null : () => _onUf(null),
                  deleteButtonTooltipMessage: 'Limpar UF',
                ),
              ],
            ),
          ),
          Expanded(
            child: AppPagedList<Customer>(
              controller: _pagingController,
              emptyTitle: search.isNotEmpty
                  ? "Nada encontrado para '$search'"
                  : uf != null
                  ? 'Nenhum cliente em $uf'
                  : _isUnsyncedOnly
                  ? 'Tudo sincronizado.'
                  : 'Nenhum cliente cadastrado',
              emptyMessage: search.isNotEmpty
                  ? 'Confira a busca ou tente outro termo.'
                  : uf != null || _isUnsyncedOnly
                  ? null
                  : 'Cadastre o primeiro cliente.',
              emptyAction: search.isEmpty && uf == null && !_isUnsyncedOnly
                  ? FilledButton.icon(
                      onPressed: onCreate,
                      icon: const Icon(Icons.person_add_alt_1),
                      label: const Text('Novo cliente'),
                    )
                  : null,
              onRefresh: () async => _pagingController.reload(),
              itemBuilder: (context, customer) => CustomerCard(
                customer: customer,
                isSyncing: isSyncing,
                onTap: () => unawaited(_openDetail(customer)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
