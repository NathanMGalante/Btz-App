import 'package:material_ui/material_ui.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';

/// Estados de tela cheia das listas: carregando, erro e vazio.
/// Todos usam o mesmo layout centralizado ([_StateLayout]).
class LoadingStateView extends StatelessWidget {
  const LoadingStateView({super.key, this.message = 'Carregando…'});

  final String message;

  @override
  Widget build(BuildContext context) =>
      _StateLayout(icon: const CircularProgressIndicator(), title: message);
}

/// Erro ao carregar, com botão para tentar de novo.
class ErrorStateView extends StatelessWidget {
  const ErrorStateView({
    required this.onRetry,
    super.key,
    this.title = 'Não foi possível carregar',
    this.message,
  });

  final VoidCallback onRetry;
  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) => _StateLayout(
    icon: Icon(
      Icons.error_outline,
      size: AppSizes.stateIcon,
      color: context.appColors.danger,
    ),
    title: title,
    message: message,
    action: FilledButton.icon(
      onPressed: onRetry,
      icon: const Icon(Icons.refresh),
      label: const Text('Tentar novamente'),
    ),
  );
}

/// Lista sem itens; [action] opcional (ex.: criar o primeiro).
class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    required this.title,
    super.key,
    this.message,
    this.icon = Icons.inbox_outlined,
    this.action,
  });

  final String title;
  final String? message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => _StateLayout(
    icon: Icon(
      icon,
      size: AppSizes.stateIcon,
      color: context.appColors.inkMuted,
    ),
    title: title,
    message: message,
    action: action,
  );
}

/// Ícone, título, mensagem e ação empilhados no centro.
class _StateLayout extends StatelessWidget {
  const _StateLayout({
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final Widget icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(height: AppSpacing.lg),
            Text(title, style: text.titleMedium, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                message!,
                style: text.bodyMedium?.copyWith(
                  color: context.appColors.inkMuted,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: AppSpacing.xxl),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
