import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/widgets/app_card.dart';

void main() {
  Future<void> pumpCard(WidgetTester tester, AppCard card) => tester.pumpWidget(
    MaterialApp(
      // Só a paleta: AppTheme carregaria Google Fonts no teste.
      theme: ThemeData(extensions: const [AppColors.light]),
      home: Scaffold(body: card),
    ),
  );

  testWidgets('sombra mínima, contorno border, toque no card', (tester) async {
    var taps = 0;
    await pumpCard(
      tester,
      AppCard(onTap: () => taps++, child: const Text('x')),
    );

    final box = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(AppCard),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final shadow = (box.decoration as BoxDecoration).boxShadow!.single;
    expect(shadow.offset.dy, AppSizes.cardShadowOffsetY);
    expect(shadow.blurRadius, AppSizes.cardShadowBlur);
    final shape =
        tester
                .widget<Material>(
                  find.descendant(
                    of: find.byType(AppCard),
                    matching: find.byType(Material),
                  ),
                )
                .shape!
            as RoundedRectangleBorder;
    expect(shape.side.color, AppColors.light.border);

    await tester.tap(find.text('x'));
    expect(taps, 1);
  });

  testWidgets('borderColor desenha contorno de destaque', (tester) async {
    await pumpCard(
      tester,
      const AppCard(borderColor: Colors.orange, child: Text('x')),
    );
    final shape =
        tester
                .widget<Material>(
                  find.descendant(
                    of: find.byType(AppCard),
                    matching: find.byType(Material),
                  ),
                )
                .shape!
            as RoundedRectangleBorder;
    expect(shape.side.color, Colors.orange);
    expect(find.byType(InkWell), findsNothing);
  });
}
