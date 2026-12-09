import 'package:field_orders/modules/customers/pages/customers_page.dart';
import 'package:field_orders/modules/home/home_tab.dart';
import 'package:field_orders/modules/home/home_tab_controller.dart';
import 'package:field_orders/modules/orders/pages/orders_page.dart';
import 'package:field_orders/modules/products/pages/products_page.dart';
import 'package:field_orders/modules/profile/pages/profile_page.dart';
import 'package:field_orders/shared/routes/app_routes.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_status.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';
import 'package:field_orders/shared/widgets/notice_banner.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  static const _tabs = [
    OrdersPage(),
    CustomersPage(),
    ProductsPage(),
    ProfilePage(),
  ];

  bool _isExitDialogOpen = false;

  Future<void> _confirmExit() async {
    if (_isExitDialogOpen) return;
    _isExitDialogOpen = true;
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sair do app?'),
        content: const Text('Deseja realmente sair do aplicativo?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sair'),
          ),
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Permanecer'),
          ),
        ],
      ),
    );
    _isExitDialogOpen = false;
    if (shouldExit == true) await SystemNavigator.pop();
  }

  Future<Object?> _redirectToLoginPage(BuildContext context) {
    return Navigator.of(context)
        .pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = ref.watch(homeTabProvider).index;
    final isOnline = ref.watch(isOnlineProvider).value ?? true;
    final isExpired =
        ref.watch(sessionControllerProvider).status ==
        SessionStatus.expiredOffline;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (currentIndex == HomeTab.orders.index) {
          _confirmExit();
        } else {
          ref.read(homeTabProvider.notifier).select(HomeTab.orders);
        }
      },
      child: Scaffold(
        body: Column(
          children: [
            if (isExpired)
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    0,
                  ),
                  child: NoticeBanner(
                    type: NoticeType.warning,
                    message:
                        'Sessão expirada. Você pode continuar criando pedidos, '
                        'mas precisará fazer login para sincronizar.',
                    action: isOnline
                        ? TextButton(
                            onPressed: () => _redirectToLoginPage(context),
                            child: const Text('Entrar'),
                          )
                        : null,
                  ),
                ),
              ),
            Expanded(
              child: MediaQuery(
                data: MediaQuery.of(context)
                    .removePadding(removeTop: isExpired)
                    .removeViewInsets(removeBottom: true),
                child: IndexedStack(index: currentIndex, children: _tabs),
              ),
            ),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isOnline) const _OfflineStrip(),
            NavigationBar(
              selectedIndex: currentIndex,
              onDestinationSelected: (index) => ref
                  .read(homeTabProvider.notifier)
                  .select(HomeTab.values[index]),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  selectedIcon: Icon(Icons.receipt_long),
                  label: 'Pedidos',
                ),
                NavigationDestination(
                  icon: Icon(Icons.storefront_outlined),
                  selectedIcon: Icon(Icons.storefront),
                  label: 'Clientes',
                ),
                NavigationDestination(
                  icon: Icon(Icons.inventory_2_outlined),
                  selectedIcon: Icon(Icons.inventory_2),
                  label: 'Produtos',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Perfil',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OfflineStrip extends StatelessWidget {
  const _OfflineStrip();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      liveRegion: true,
      child: ColoredBox(
        color: colors.offBg,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Center(
            child: Text(
              'Você está offline',
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: colors.offInk),
            ),
          ),
        ),
      ),
    );
  }
}
