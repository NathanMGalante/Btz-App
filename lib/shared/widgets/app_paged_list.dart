import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/shared/network/api_constants.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/widgets/list_state_views.dart';

/// Lista com rolagem infinita usada por pedidos, clientes, produtos e usuários.
/// A tela cria e guarda o [controller]; aqui só desenhamos os estados
/// (carregando, erro, vazio, fim da página) e o "puxar para atualizar".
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

  /// Botão no estado vazio (ex.: criar o primeiro).
  final Widget? emptyAction;

  /// Chamado no gesto de puxar para baixo.
  final Future<void> Function() onRefresh;

  /// Próxima página quando a anterior veio cheia; página incompleta = fim.
  static int? nextPageKey<T>(PagingState<int, T> state) {
    if (!state.hasFetched) return 1;
    final isFull = state.pages.last.length == ApiConstants.defaultPageSize;
    return isFull ? state.nextIntPageKey : null;
  }

  /// Mensagem que pode ir para a tela; erro técnico vira texto genérico.
  static String errorMessageOf(Object? error) =>
      error is ApiException ? error.message : _genericErrorMessage;

  @override
  Widget build(BuildContext context) => PagingListener(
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
          // Erro numa página do meio: mantém o que já carregou e oferece retry.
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

/// Único jeito de recarregar as listas da tela.
extension PagingReload<T> on PagingController<int, T> {
  /// Recomeça da 1ª página. Pede já: `refresh` de lista ainda na 1ª página
  /// não notifica a tela, e a consulta em voo (descartada) ficaria sem outra
  /// no lugar — loading eterno.
  void reload() {
    refresh();
    fetchNextPage();
  }
}
