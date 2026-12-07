import 'package:field_orders/shared/session/session_status.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/customers/pages/customers_page.dart';
import 'package:field_orders/modules/home/home_tab.dart';
import 'package:field_orders/modules/home/home_tab_controller.dart';
import 'package:field_orders/modules/orders/pages/orders_page.dart';
import 'package:field_orders/modules/products/pages/products_page.dart';
import 'package:field_orders/modules/profile/pages/profile_page.dart';
import 'package:field_orders/shared/routes/app_routes.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/utils/connectivity_service.dart';
import 'package:field_orders/shared/widgets/notice_banner.dart';

/// Shell com a barra inferior. Cada aba mantém seu estado ao trocar.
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

  // Voltar na home fecharia o app: confirma antes, pois toques repetidos
  // (aparelho lento) saem sem querer. A flag evita empilhar diálogos.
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

  @override
  Widget build(BuildContext context) {
    final currentIndex = ref.watch(homeTabProvider).index;
    final isOnline = ref.watch(isOnlineProvider).value ?? true;
    final isExpired =
        ref.watch(sessionControllerProvider).status ==
        SessionStatus.expiredOffline;
    final hasBanner = !isOnline || isExpired;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit();
      },
      child: Scaffold(
        body: Column(
          children: [
            if (hasBanner)
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    0,
                  ),
                  child: isExpired
                      ? NoticeBanner(
                          type: NoticeType.warning,
                          message:
                              'Sessão expirada. Você pode continuar criando pedidos, '
                              'mas precisará fazer login para sincronizar.',
                          action: isOnline
                              ? TextButton(
                                  onPressed: () => Navigator.of(context)
                                      .pushNamedAndRemoveUntil(
                                        AppRoutes.login,
                                        (_) => false,
                                      ),
                                  child: const Text('Entrar'),
                                )
                              : null,
                        )
                      : const NoticeBanner(
                          message:
                              'Você está offline. As alterações ficam salvas e '
                              'são enviadas quando a conexão voltar.',
                        ),
                ),
              ),
            Expanded(
              // O banner já ocupa a área do status bar. Este Scaffold já encolhe
              // o corpo com o teclado; sem tirar o inset, o Scaffold de cada aba
              // desconta o teclado de novo e a tela some (busca focada).
              child: MediaQuery(
                data: MediaQuery.of(context)
                    .removePadding(removeTop: hasBanner)
                    .removeViewInsets(removeBottom: true),
                child: IndexedStack(index: currentIndex, children: _tabs),
              ),
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: currentIndex,
          onDestinationSelected: (index) =>
              ref.read(homeTabProvider.notifier).select(HomeTab.values[index]),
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
      ),
    );
  }
}
