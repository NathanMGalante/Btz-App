import 'package:flutter_test/flutter_test.dart';
import 'package:field_orders/shared/utils/debouncer.dart';

void main() {
  const delay = Duration(milliseconds: 300);
  final cancelled = throwsA(isA<DebounceCancelledException>());

  // testWidgets usa relógio falso: pump avança o tempo sem esperar.
  testWidgets('chamadas rápidas: só a última roda e devolve o valor', (
    tester,
  ) async {
    final debouncer = Debouncer();
    final calls = <int>[];
    final replaced = <Future<void>>[];
    late Future<int> last;

    for (var i = 1; i <= 3; i++) {
      last = debouncer.run(delay, () async {
        calls.add(i);
        return i;
      });
      // Escuta já: o erro da substituída não pode ficar sem tratamento.
      if (i < 3) replaced.add(expectLater(last, cancelled));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(calls, isEmpty);

    await tester.pump(delay);
    expect(calls, [3]);
    expect(await last, 3);
    await Future.wait(replaced);
  });

  testWidgets('dispose cancela a chamada pendente', (tester) async {
    final debouncer = Debouncer();
    var called = false;

    final result = expectLater(
      debouncer.run(delay, () async => called = true),
      cancelled,
    );
    debouncer.dispose();
    await tester.pump(delay);

    expect(called, isFalse);
    await result;
  });
}
