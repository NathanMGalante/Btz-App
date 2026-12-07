import 'package:field_orders/modules/splash/splash_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/splash/splash_controller.dart';
import 'package:field_orders/shared/routes/app_routes.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/widgets/app_logo.dart';
import 'package:field_orders/shared/widgets/list_state_views.dart';

/// Logo e loading enquanto a sessão carrega; depois troca de rota.
class SplashPage extends ConsumerWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Decidiu a rota: substitui o splash para não voltar a ele.
    ref.listen(splashControllerProvider, (_, next) {
      final route = switch (next.value) {
        SplashRoute.login => AppRoutes.login,
        SplashRoute.biometric => AppRoutes.biometric,
        SplashRoute.home => AppRoutes.home,
        null => null,
      };
      if (route != null) Navigator.of(context).pushReplacementNamed(route);
    });

    final splash = ref.watch(splashControllerProvider);
    return Scaffold(
      body: splash.hasError
          ? ErrorStateView(
              title: 'Não foi possível abrir o app',
              onRetry: () => ref.invalidate(splashControllerProvider),
            )
          : Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppLogo(),
                  const SizedBox(height: AppSpacing.xxl),
                  Text(
                    'Pedidos em Campo',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.xxxl),
                  const CircularProgressIndicator(),
                ],
              ),
            ),
    );
  }
}
