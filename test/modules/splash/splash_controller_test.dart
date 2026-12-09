import 'package:field_orders/modules/splash/splash_controller.dart';
import 'package:field_orders/modules/splash/splash_route.dart';
import 'package:field_orders/shared/session/session_controller.dart';
import 'package:field_orders/shared/session/session_state.dart';
import 'package:field_orders/shared/session/session_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeSessionController extends SessionController {
  FakeSessionController(this._status);

  final SessionStatus _status;

  @override
  SessionState build() => const SessionState(status: SessionStatus.loading);

  @override
  Future<void> start() async {
    await Future<void>.delayed(Duration.zero);
    state = SessionState(status: _status);
  }
}

void main() {
  Future<SplashRoute> routeFor(SessionStatus status) {
    final container = ProviderContainer(
      overrides: [
        sessionControllerProvider.overrideWith(
          () => FakeSessionController(status),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container.read(splashControllerProvider.future);
  }

  test('should map each session status to its route', () async {
    expect(await routeFor(SessionStatus.locked), SplashRoute.biometric);
    expect(await routeFor(SessionStatus.authenticated), SplashRoute.home);
    expect(await routeFor(SessionStatus.expiredOffline), SplashRoute.home);
    expect(await routeFor(SessionStatus.unauthenticated), SplashRoute.login);
  });
}
