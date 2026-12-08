import 'package:field_orders/modules/home/home_tab.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HomeTabController extends Notifier<HomeTab> {
  @override
  HomeTab build() {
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
