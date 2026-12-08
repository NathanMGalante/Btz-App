import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/debouncer.dart';
import 'package:field_orders/shared/widgets/app_paged_list.dart';
import 'package:field_orders/shared/widgets/search_field.dart';

class PickerSheet<T> extends StatefulWidget {
  const PickerSheet({
    required this.title,
    required this.hint,
    required this.fetchPage,
    required this.itemBuilder,
    super.key,
  });

  static const maxHeightFactor = 0.85;

  final String title;
  final String hint;
  final Future<List<T>> Function(int page, String search) fetchPage;
  final Widget Function(BuildContext context, T item, VoidCallback onTap)
  itemBuilder;

  @override
  State<PickerSheet<T>> createState() => _PickerSheetState<T>();
}

class _PickerSheetState<T> extends State<PickerSheet<T>> {
  late final _pagingController = PagingController<int, T>(
    getNextPageKey: AppPagedList.nextPageKey,
    fetchPage: _fetchPage,
  );
  final _debouncer = Debouncer();

  Duration _firstPageDelay = Duration.zero;

  String _search = '';

  Future<List<T>> _fetchPage(int page) {
    Future<List<T>> fetch() => widget.fetchPage(page, _search);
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

  void _onSearch(String value) {
    _search = value;
    _firstPageDelay = AppDurations.searchDebounce;
    _pagingController.reload();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight:
          MediaQuery.sizeOf(context).height * PickerSheet.maxHeightFactor,
    ),
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppSpacing.md),
                SearchField(
                  hint: widget.hint,
                  onChanged: _onSearch,
                  pagingController: _pagingController,
                ),
              ],
            ),
          ),
          Expanded(
            child: AppPagedList<T>(
              controller: _pagingController,
              emptyTitle: 'Nada encontrado',
              emptyMessage:
                  'Atualize a lista na aba correspondente '
                  'quando estiver online.',
              onRefresh: () async => _pagingController.reload(),
              itemBuilder: (context, item) => widget.itemBuilder(
                context,
                item,
                () => Navigator.of(context).pop(item),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Abre o [PickerSheet] e devolve o item escolhido (ou `null` se fechou).
Future<T?> showPickerSheet<T>(BuildContext context, PickerSheet<T> sheet) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => sheet,
    );
