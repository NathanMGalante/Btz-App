import 'package:field_orders/modules/splash/splash_route.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Restaura a sessão salva e traduz o status em rota inicial.
class SplashController extends AsyncNotifier<SplashRoute> {
  @override
  Future<SplashRoute> build() async {
    await ref.read(sessionControllerProvider.notifier).start();
    return switch (ref.read(sessionControllerProvider).status) {
      SessionStatus.locked => SplashRoute.biometric,
      SessionStatus.authenticated ||
      SessionStatus.expiredOffline => SplashRoute.home,
      SessionStatus.loading ||
      SessionStatus.unauthenticated => SplashRoute.login,
    };
  }
}

final splashControllerProvider =
    AsyncNotifierProvider<SplashController, SplashRoute>(SplashController.new);
