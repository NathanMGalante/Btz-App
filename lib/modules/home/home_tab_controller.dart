import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:field_orders/modules/home/home_tab.dart';
import 'package:field_orders/shared/session/session_controller.dart';

/// Aba ativa do shell. Outras telas trocam a aba por aqui
/// (ex.: "Ver pedidos" no detalhe do cliente).
class HomeTabController extends Notifier<HomeTab> {
  @override
  HomeTab build() {
    // Outro login volta para Pedidos, como um shell novo.
    ref.watch(
      sessionControllerProvider.select((session) => session.user?.uuid),
    );
    return HomeTab.orders;
  }

  void select(HomeTab tab) => state = tab;
}

final homeTabProvider = NotifierProvider<HomeTabController, HomeTab>(
  HomeTabController.new,
);
