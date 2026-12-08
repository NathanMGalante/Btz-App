import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/products/models/product.dart';
import 'package:field_orders/modules/products/pages/product_detail_page.dart';
import 'package:field_orders/modules/products/pages/product_form_page.dart';
import 'package:field_orders/modules/products/products_controller.dart';
import 'package:field_orders/modules/products/widgets/product_card.dart';
import 'package:field_orders/modules/sync/sync_controller.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/debouncer.dart';
import 'package:field_orders/shared/widgets/app_paged_list.dart';
import 'package:field_orders/shared/widgets/search_field.dart';

class ProductsPage extends ConsumerStatefulWidget {
  const ProductsPage({super.key});

  @override
  ConsumerState<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends ConsumerState<ProductsPage> {
  late final _pagingController = PagingController<int, Product>(
    getNextPageKey: AppPagedList.nextPageKey,
    fetchPage: _fetchPage,
  );
  final _debouncer = Debouncer();

  Duration _firstPageDelay = Duration.zero;

  bool _isUnsyncedOnly = false;

  bool? _isActive;

  Future<List<Product>> _fetchPage(int page) {
    final isUnsyncedOnly = _isUnsyncedOnly;
    final isActive = _isActive;
    Future<List<Product>> fetch() => ref
        .read(productsControllerProvider.notifier)
        .fetchPage(
          page,
          onRefreshError: _showMessage,
          isUnsyncedOnly: isUnsyncedOnly,
          isActive: isActive,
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
    ref.read(productsControllerProvider.notifier).setSearch(value);
    _firstPageDelay = AppDurations.searchDebounce;
    _pagingController.reload();
  }

  void _onFilter({required bool isUnsyncedOnly, required bool? isActive}) {
    setState(() {
      _isUnsyncedOnly = isUnsyncedOnly;
      _isActive = isActive;
    });
    _firstPageDelay = AppDurations.filterDebounce;
    _pagingController.reload();
  }

  Future<void> _openForm() async {
    final saved = await Navigator.of(
      context,
    ).push<Product>(MaterialPageRoute(builder: (_) => const ProductFormPage()));
    if (saved != null) _pagingController.reload();
  }

  Future<void> _openDetail(Product product) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => ProductDetailPage(
        product: product,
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
    final search = ref.watch(productsControllerProvider).trim();
    final isSyncing = ref.watch(
      syncControllerProvider.select((sync) => sync.isSyncing),
    );
    void onCreate() => unawaited(_openForm());
    return Scaffold(
      appBar: AppBar(
        title: const Text('Produtos'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: IconButton.filledTonal(
              tooltip: 'Novo produto',
              onPressed: onCreate,
              icon: const Icon(Icons.add_box_outlined),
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
              hint: 'Buscar por nome ou SKU',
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
                for (final (label, isActive) in [
                  ('Todos', null),
                  ('Ativos', true),
                  ('Inativos', false),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _isActive == isActive,
                    onSelected: (_) => _onFilter(
                      isUnsyncedOnly: _isUnsyncedOnly,
                      isActive: isActive,
                    ),
                  ),
                FilterChip(
                  label: const Text('Não sincronizados'),
                  selected: _isUnsyncedOnly,
                  onSelected: (isUnsyncedOnly) => _onFilter(
                    isUnsyncedOnly: isUnsyncedOnly,
                    isActive: _isActive,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: AppPagedList<Product>(
              controller: _pagingController,
              emptyTitle: search.isNotEmpty
                  ? "Nada encontrado para '$search'"
                  : _isUnsyncedOnly
                  ? 'Tudo sincronizado.'
                  : _isActive != null
                  ? 'Nenhum produto ${_isActive! ? 'ativo' : 'inativo'}'
                  : 'Nenhum produto cadastrado',
              emptyMessage: search.isNotEmpty
                  ? 'Confira a busca ou tente outro termo.'
                  : _isUnsyncedOnly || _isActive != null
                  ? null
                  : 'Cadastre o primeiro produto.',
              emptyAction:
                  search.isEmpty && !_isUnsyncedOnly && _isActive == null
                  ? FilledButton.icon(
                      onPressed: onCreate,
                      icon: const Icon(Icons.add_box_outlined),
                      label: const Text('Novo produto'),
                    )
                  : null,
              onRefresh: () async => _pagingController.reload(),
              itemBuilder: (context, product) => ProductCard(
                product: product,
                isSyncing: isSyncing,
                onTap: () => unawaited(_openDetail(product)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
