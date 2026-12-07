import 'package:field_orders/shared/providers/theme_mode_controller.dart';
import 'package:field_orders/shared/routes/app_routes.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:field_orders/shared/session/session_status.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class App extends ConsumerWidget {
  const App({super.key});

  void _unauthenticatedRedirect(SessionState? previous, SessionState next) {
    final wasSignedIn =
        previous != null && previous.status != SessionStatus.loading;
    if (wasSignedIn && next.status == SessionStatus.unauthenticated) {
      AppRoutes.navigatorKey.currentState?.pushNamedAndRemoveUntil(
        AppRoutes.login,
        (_) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(sessionControllerProvider, _unauthenticatedRedirect);
    return MaterialApp(
      title: 'Pedidos em Campo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ref.watch(themeModeProvider),
      navigatorKey: AppRoutes.navigatorKey,
      initialRoute: AppRoutes.splash,
      routes: AppRoutes.routes,
    );
  }
}
