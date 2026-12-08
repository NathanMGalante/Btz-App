import 'package:field_orders/modules/auth/auth_controller.dart';
import 'package:field_orders/modules/auth/widgets/biometric_offer_sheet.dart';
import 'package:field_orders/shared/routes/app_routes.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_status.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/validators.dart';
import 'package:field_orders/shared/widgets/app_logo.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isShowingPassword = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    final controller = ref.read(authControllerProvider.notifier);
    await controller.login(
      email: _emailController.text,
      password: _passwordController.text,
    );
    final state = ref.read(authControllerProvider);
    if (!mounted || state.errorMessage != null) return;

    if (state.shouldOfferBiometric) await BiometricOfferSheet.show(context);
    if (!mounted) return;
    await Navigator.of(context).pushReplacementNamed(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authControllerProvider);
    final theme = Theme.of(context);
    final isLocked =
        ref.watch(sessionControllerProvider).status == SessionStatus.locked;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AppLogo(height: AppSizes.logoHeightCompact),
                    const SizedBox(height: AppSpacing.xxl),
                    Text(
                      'Entrar',
                      style: theme.textTheme.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.xxxl),
                    TextFormField(
                      controller: _emailController,
                      enabled: !state.isLoading,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'E-mail',
                        prefixIcon: Icon(Icons.mail_outline),
                      ),
                      validator: Validators.email,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    TextFormField(
                      controller: _passwordController,
                      enabled: !state.isLoading,
                      obscureText: !_isShowingPassword,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.password],
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'Senha',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: _isShowingPassword
                              ? 'Ocultar senha'
                              : 'Mostrar senha',
                          icon: Icon(
                            _isShowingPassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(
                            () => _isShowingPassword = !_isShowingPassword,
                          ),
                        ),
                      ),
                      validator: Validators.password,
                    ),
                    if (state.errorMessage != null) ...[
                      const SizedBox(height: AppSpacing.lg),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          state.errorMessage!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xxl),
                    FilledButton(
                      onPressed: state.isLoading ? null : _submit,
                      child: state.isLoading
                          ? const SizedBox.square(
                              dimension: AppSizes.icon,
                              child: CircularProgressIndicator(
                                strokeWidth: AppSizes.progressStroke,
                              ),
                            )
                          : const Text('Entrar'),
                    ),
                    if (isLocked) ...[
                      const SizedBox(height: AppSpacing.md),
                      TextButton.icon(
                        onPressed: state.isLoading
                            ? null
                            : () => Navigator.of(context)
                                  .pushReplacementNamed(AppRoutes.biometric),
                        icon: const Icon(Icons.fingerprint),
                        label: const Text('Entrar com biometria'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
