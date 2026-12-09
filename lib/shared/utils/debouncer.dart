import 'dart:async';

class DebounceCancelledException implements Exception {
  const DebounceCancelledException();
}

class Debouncer {
  Timer? _timer;
  Completer<void>? _waiting;

  Future<T> run<T>(Duration delay, Future<T> Function() action) async {
    _cancel();
    final waiting = _waiting = Completer<void>();
    _timer = Timer(delay, waiting.complete);
    await waiting.future;
    return action();
  }

  void dispose() => _cancel();

  void _cancel() {
    _timer?.cancel();
    final waiting = _waiting;
    if (waiting != null && !waiting.isCompleted) {
      waiting.completeError(const DebounceCancelledException());
    }
  }
}
