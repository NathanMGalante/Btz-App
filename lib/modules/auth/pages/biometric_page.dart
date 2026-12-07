import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/shared/routes/app_routes.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/widgets/app_logo.dart';

/// Desbloqueio da sessão salva quando a biometria está ativada.
class BiometricPage extends ConsumerStatefulWidget {
  const BiometricPage({super.key});

  @override
  ConsumerState<BiometricPage> createState() => _BiometricPageState();
}

class _BiometricPageState extends ConsumerState<BiometricPage> {
  bool _isAuthenticating = false;
  bool _hasFailed = false;

  @override
  void initState() {
    super.initState();
    // Pede a digital assim que a tela aparece.
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  /// Abre o prompt do sistema; sucesso vai à home, falha mostra a mensagem.
  Future<void> _unlock() async {
    setState(() {
      _isAuthenticating = true;
      _hasFailed = false;
    });
    final unlocked = await ref
        .read(sessionControllerProvider.notifier)
        .unlock();
    if (!mounted) return;
    if (unlocked) {
      await Navigator.of(context).pushReplacementNamed(AppRoutes.home);
      return;
    }
    setState(() {
      _isAuthenticating = false;
      _hasFailed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final userName = ref.watch(sessionControllerProvider).user?.name;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AppLogo(),
                const SizedBox(height: AppSpacing.xxxl),
                Icon(
                  Icons.fingerprint,
                  size: AppSizes.stateIcon,
                  color: context.appColors.brandText,
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  userName == null ? 'Bem-vindo de volta' : 'Olá, $userName',
                  style: text.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.sm),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _hasFailed
                        ? 'Não foi possível confirmar sua identidade.'
                        : 'Confirme sua identidade para entrar.',
                    style: text.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxl),
                FilledButton.icon(
                  onPressed: _isAuthenticating ? null : _unlock,
                  icon: const Icon(Icons.fingerprint),
                  label: const Text('Tentar de novo'),
                ),
                const SizedBox(height: AppSpacing.sm),
                // Alternativa quando a biometria não passa.
                TextButton(
                  onPressed: _isAuthenticating
                      ? null
                      : () =>
                            Navigator.of(context)
                                .pushReplacementNamed(AppRoutes.login),
                  child: const Text('Entrar com senha'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
