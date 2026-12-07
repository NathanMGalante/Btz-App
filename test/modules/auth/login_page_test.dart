import 'package:field_orders/modules/auth/pages/login_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  bool isPasswordObscured(WidgetTester tester) => tester
      .widget<EditableText>(
        find.descendant(
          of: find.widgetWithText(TextFormField, 'Senha'),
          matching: find.byType(EditableText),
        ),
      )
      .obscureText;

  testWidgets('senha começa mascarada e alterna ao tocar no ícone', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: LoginPage())),
    );

    expect(isPasswordObscured(tester), isTrue);

    await tester.tap(find.byTooltip('Mostrar senha'));
    await tester.pump();

    expect(isPasswordObscured(tester), isFalse);
    expect(find.byTooltip('Ocultar senha'), findsOneWidget);
  });
}
