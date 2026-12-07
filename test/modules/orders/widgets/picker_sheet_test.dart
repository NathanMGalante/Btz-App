import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/modules/orders/widgets/picker_sheet.dart';
import 'package:field_orders/shared/network/api_constants.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:field_orders/shared/widgets/list_state_views.dart';

void main() {
  final calls = <(int, String)>[];
  late Completer<List<String>> response;

  Future<void> pumpPicker(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: PickerSheet<String>(
          title: 'Escolher',
          hint: 'Buscar',
          fetchPage: (page, search) {
            calls.add((page, search));
            return response.future;
          },
          itemBuilder: (_, item, onTap) =>
              SizedBox(height: 200, child: Text(item)),
        ),
      ),
    ),
  );

  List<String> fullPage(String prefix) => [
    for (var i = 0; i < ApiConstants.defaultPageSize; i++) '$prefix$i',
  ];

  // Completer criado dentro do teste: fora da zona do relógio falso o
  // future só resolveria depois do teste.
  setUp(calls.clear);

  testWidgets('busca: loading na hora, uma consulta após o debounce', (
    tester,
  ) async {
    response = Completer();
    await pumpPicker(tester);
    await tester.pump();
    response.complete(['a']);
    await tester.pumpAndSettle();
    expect(calls, [(1, '')]);
    calls.clear();
    response = Completer();

    for (final text in ['m', 'me', 'mer']) {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump(const Duration(milliseconds: 100));
      // Desde a 1ª tecla: lista carregando, spinner na busca, nada consultado.
      expect(find.byType(LoadingStateView), findsOneWidget);
      expect(find.byIcon(Icons.search), findsNothing);
      expect(find.text('a'), findsNothing);
      expect(calls, isEmpty);
    }

    await tester.pump(AppDurations.searchDebounce);
    expect(calls, [(1, 'mer')]);
    expect(find.byType(LoadingStateView), findsOneWidget);

    response.complete(['Mercado']);
    await tester.pumpAndSettle();
    expect(calls, [(1, 'mer')]);
    expect(find.byType(LoadingStateView), findsNothing);
    expect(find.byIcon(Icons.search), findsOneWidget);
    expect(find.text('Mercado'), findsOneWidget);
  });

  testWidgets('rolar até a página 2 consulta sem esperar o debounce', (
    tester,
  ) async {
    response = Completer();
    await pumpPicker(tester);
    await tester.pump();
    response.complete(fullPage('p1-'));
    await tester.pumpAndSettle();
    // Itens altos: a página 2 só é pedida ao rolar, não na abertura.
    expect(calls, [(1, '')]);
    calls.clear();
    response = Completer();

    await tester.drag(find.text('p1-0'), const Offset(0, -2000));
    await tester.pump();
    expect(calls, [(2, '')]);
    response.complete(['p2-0']);
    await tester.pumpAndSettle();
  });
}
