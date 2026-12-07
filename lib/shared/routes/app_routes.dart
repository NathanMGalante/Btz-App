import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/auth/pages/biometric_page.dart';
import 'package:field_orders/modules/auth/pages/login_page.dart';
import 'package:field_orders/modules/home/pages/home_page.dart';
import 'package:field_orders/modules/splash/pages/splash_page.dart';
import 'package:field_orders/modules/users/pages/users_page.dart';

/// Rotas nomeadas do app. [navigatorKey] permite navegar fora de um
/// `BuildContext` (ex.: voltar ao login quando a sessão cai).
abstract final class AppRoutes {
  static const String splash = '/';
  static const String login = '/login';
  static const String biometric = '/biometric';
  static const String home = '/home';
  static const String users = '/users';

  static final navigatorKey = GlobalKey<NavigatorState>();

  static final Map<String, WidgetBuilder> routes = {
    splash: (_) => const SplashPage(),
    login: (_) => const LoginPage(),
    biometric: (_) => const BiometricPage(),
    home: (_) => const HomePage(),
    users: (_) => const UsersPage(),
  };
}
