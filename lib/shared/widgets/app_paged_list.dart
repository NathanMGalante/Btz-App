import 'package:field_orders/shared/network/api_constants.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/widgets/list_state_views.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';

class AppPagedList<T> extends StatelessWidget {
  const AppPagedList({
    required this.controller,
    required this.itemBuilder,
    required this.emptyTitle,
    required this.onRefresh,
    super.key,
    this.emptyMessage,
    this.emptyAction,
  });

  static const _genericErrorMessage = 'Tente novamente em instantes.';

  final PagingController<int, T> controller;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final String emptyTitle;
  final String? emptyMessage;

  final Widget? emptyAction;

  final Future<void> Function() onRefresh;

  static int? nextPageKey<T>(PagingState<int, T> state) {
    if (!state.hasFetched) return 1;
    final isFull = state.pages.last.length == ApiConstants.defaultPageSize;
    return isFull ? state.nextIntPageKey : null;
  }

  static String errorMessageOf(Object? error) =>
      error is ApiException ? error.message : _genericErrorMessage;

  @override
  Widget build(BuildContext context) {
    return PagingListener(
      controller: controller,
      builder: (context, state, fetchNextPage) => RefreshIndicator(
        onRefresh: onRefresh,
        child: PagedListView<int, T>.separated(
          state: state,
          fetchNextPage: fetchNextPage,
          padding: const EdgeInsets.all(AppSpacing.lg),
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
          builderDelegate: PagedChildBuilderDelegate<T>(
            itemBuilder: (context, item, _) => itemBuilder(context, item),
            firstPageProgressIndicatorBuilder: (_) => const LoadingStateView(),
            firstPageErrorIndicatorBuilder: (_, error) => ErrorStateView(
              message: errorMessageOf(error),
              onRetry: controller.reload,
            ),
            newPageErrorIndicatorBuilder: (_, _) => Center(
              child: TextButton.icon(
                onPressed: fetchNextPage,
                icon: const Icon(Icons.refresh),
                label: const Text('Tentar carregar mais'),
              ),
            ),
            noItemsFoundIndicatorBuilder: (_) => EmptyStateView(
              title: emptyTitle,
              message: emptyMessage,
              action: emptyAction,
            ),
          ),
        ),
      ),
    );
  }
}

extension PagingReload<T> on PagingController<int, T> {
  void reload() {
    refresh();
    fetchNextPage();
  }
}
