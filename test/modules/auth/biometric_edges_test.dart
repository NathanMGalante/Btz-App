import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/auth/auth_controller.dart';
import 'package:field_orders/modules/auth/widgets/biometric_offer_sheet.dart';
import 'package:field_orders/shared/theme/app_theme.dart';

/// Sensor simulado: [confirmed] é a resposta; grava só em [saved].
class FakeAuthController extends AuthController {
  bool confirmed = true;
  int confirmCalls = 0;
  final saved = <bool>[];

  @override
  Future<bool> confirmBiometric() async {
    confirmCalls++;
    return confirmed;
  }

  @override
  Future<void> enableBiometric() async => saved.add(true);

  @override
  Future<void> disableBiometric() async => saved.add(false);
}

void main() {
  late FakeAuthController auth;

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.light;
    await GoogleFonts.pendingFonts();
  });

  setUp(() => auth = FakeAuthController());

  Future<void> pumpSheet(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authControllerProvider.overrideWith(() => auth)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => BiometricOfferSheet.show(context),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  group('BiometricOfferSheet', () {
    testWidgets('Ativar confirmado pede biometria e grava', (tester) async {
      await pumpSheet(tester);

      await tester.tap(find.text('Ativar biometria'));
      await tester.pumpAndSettle();

      expect(auth.confirmCalls, 1);
      expect(auth.saved, [true]);
      expect(find.byType(BiometricOfferSheet), findsNothing);
      expect(find.text(BiometricOfferSheet.notEnabledMessage), findsNothing);
    });

    testWidgets('Ativar cancelado não grava, fecha e avisa', (tester) async {
      auth.confirmed = false;
      await pumpSheet(tester);

      await tester.tap(find.text('Ativar biometria'));
      await tester.pumpAndSettle();

      expect(auth.confirmCalls, 1);
      expect(auth.saved, isEmpty);
      expect(find.byType(BiometricOfferSheet), findsNothing);
      expect(find.text(BiometricOfferSheet.notEnabledMessage), findsOneWidget);
    });

    testWidgets('Agora não grava sem pedir biometria', (tester) async {
      await pumpSheet(tester);

      await tester.tap(find.text('Agora não'));
      await tester.pumpAndSettle();

      expect(auth.confirmCalls, 0);
      expect(auth.saved, [false]);
    });
  });
}
