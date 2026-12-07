import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/shared/utils/validators.dart';
import 'package:field_orders/shared/widgets/search_field.dart';

void main() {
  Future<void> pumpField(WidgetTester tester, ValueChanged<String> onChanged) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SearchField(hint: 'Buscar', onChanged: onChanged),
          ),
        ),
      );

  testWidgets('busca é cortada em 150 caracteres', (tester) async {
    String? searched;
    await pumpField(tester, (v) => searched = v);

    await tester.enterText(find.byType(TextField), 'a' * 200);
    await tester.pump();

    expect(searched, hasLength(Validators.searchMaxLength));
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      hasLength(Validators.searchMaxLength),
    );
  });

  testWidgets('avisa a cada tecla, sem esperar', (tester) async {
    final searched = <String>[];
    await pumpField(tester, searched.add);

    for (final text in ['m', 'me ', '']) {
      await tester.enterText(find.byType(TextField), text);
    }
    expect(searched, ['m', 'me', '']);
  });
}
