import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:mocktail/mocktail.dart';
import 'package:field_orders/shared/utils/biometric_auth_utils.dart';

class MockLocalAuthentication extends Mock implements LocalAuthentication {}

void main() {
  test('pede só biometria: PIN do aparelho não destrava o app', () async {
    final auth = MockLocalAuthentication();
    final original = BiometricAuthUtils.auth;
    BiometricAuthUtils.auth = auth;
    addTearDown(() => BiometricAuthUtils.auth = original);
    when(
      () => auth.authenticate(
        localizedReason: any(named: 'localizedReason'),
        authMessages: any(named: 'authMessages'),
        biometricOnly: any(named: 'biometricOnly'),
        persistAcrossBackgrounding: any(named: 'persistAcrossBackgrounding'),
      ),
    ).thenAnswer((_) async => true);

    expect(await BiometricAuthUtils.authenticate(), isTrue);

    verify(
      () => auth.authenticate(
        localizedReason: any(named: 'localizedReason'),
        authMessages: any(named: 'authMessages'),
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      ),
    ).called(1);
  });
}
