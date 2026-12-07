import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/auth/auth_controller.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';

/// Oferecida uma única vez, depois do 1º login no aparelho.
class BiometricOfferSheet extends ConsumerWidget {
  const BiometricOfferSheet({super.key});

  /// Só fecha respondendo: sem arrastar nem tocar fora.
  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => const BiometricOfferSheet(),
  );

  static const notEnabledMessage =
      'Biometria não ativada. Você pode ativar depois no Perfil.';

  /// Salva a resposta e fecha o sheet. Ativar pede a biometria antes; se
  /// cancelar/falhar, não grava e avisa.
  Future<void> _answer(
    BuildContext context,
    WidgetRef ref, {
    required bool shouldEnable,
  }) async {
    final controller = ref.read(authControllerProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    if (shouldEnable && !await controller.confirmBiometric()) {
      if (context.mounted) Navigator.of(context).pop();
      messenger.showSnackBar(const SnackBar(content: Text(notEnabledMessage)));
      return;
    }
    await (shouldEnable
        ? controller.enableBiometric()
        : controller.disableBiometric());
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xxl,
          0,
          AppSpacing.xxl,
          AppSpacing.xxl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.fingerprint, size: AppSizes.stateIcon),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Entrar com biometria?',
              style: text.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Use a digital ou o rosto para abrir o app sem digitar a senha. '
              'Você pode mudar isso no Perfil.',
              style: text.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xxl),
            FilledButton(
              onPressed: () => _answer(context, ref, shouldEnable: true),
              child: const Text('Ativar biometria'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: () => _answer(context, ref, shouldEnable: false),
              child: const Text('Agora não'),
            ),
          ],
        ),
      ),
    );
  }
}
