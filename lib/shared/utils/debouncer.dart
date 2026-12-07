import 'dart:async';

/// Chamada de [Debouncer.run] substituída por outra antes de sair.
class DebounceCancelledException implements Exception {
  const DebounceCancelledException();
}

/// Adia a ação até passar o tempo sem nova chamada; só a última roda.
/// Uma instância por lista, descartada no `dispose` da tela.
class Debouncer {
  Timer? _timer;
  Completer<void>? _waiting;

  /// Espera [delay] sem nova chamada e devolve o resultado de [action].
  /// A chamada substituída não roda a ação e falha com
  /// [DebounceCancelledException]: o `PagingController` já descartou essa
  /// operação no `refresh` e ignora o resultado dela.
  Future<T> run<T>(Duration delay, Future<T> Function() action) async {
    _cancel();
    final waiting = _waiting = Completer<void>();
    _timer = Timer(delay, waiting.complete);
    await waiting.future;
    return action();
  }

  /// Chamar no `dispose` da tela: nada roda depois de sair dela.
  void dispose() => _cancel();

  void _cancel() {
    _timer?.cancel();
    final waiting = _waiting;
    if (waiting != null && !waiting.isCompleted) {
      waiting.completeError(const DebounceCancelledException());
    }
  }
}
