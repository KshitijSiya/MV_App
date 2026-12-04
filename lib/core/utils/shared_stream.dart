// lib/core/utils/shared_stream.dart

import 'dart:async';

/// Shares ONE subscription to [source] between any number of listeners
/// (CONVENTIONS §12, T08).
///
/// - The source is listened to once, when the first listener arrives.
/// - A listener that arrives later gets the latest value (or error) at once,
///   so a `StreamBuilder` built after the first snapshot doesn't wait forever.
/// - Listeners can come and go (for example a widget that is rebuilt or moved);
///   the source stays open until [dispose] is called by the owner, usually in
///   `State.dispose()` or when its input (like the selected year) changes.
class SharedStream<T> {
  SharedStream(this._source);

  final Stream<T> _source;
  StreamSubscription<T>? _sub;
  final Set<MultiStreamController<T>> _listeners = {};

  bool _hasValue = false;
  T? _value;
  Object? _error;
  StackTrace? _stackTrace;
  bool _disposed = false;

  late final Stream<T> stream = Stream<T>.multi((controller) {
    if (_disposed) {
      controller.close();
      return;
    }
    if (_hasValue) {
      controller.add(_value as T);
    } else if (_error != null) {
      controller.addError(_error!, _stackTrace);
    }
    _listeners.add(controller);
    controller.onCancel = () => _listeners.remove(controller);
    _sub ??= _source.listen(
      (value) {
        _hasValue = true;
        _value = value;
        _error = null;
        for (final l in List.of(_listeners)) {
          l.add(value);
        }
      },
      onError: (Object error, StackTrace st) {
        _hasValue = false;
        _error = error;
        _stackTrace = st;
        for (final l in List.of(_listeners)) {
          l.addError(error, st);
        }
      },
    );
  });

  /// Stops the source subscription and closes every listener.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _sub?.cancel();
    _sub = null;
    for (final l in List.of(_listeners)) {
      l.close();
    }
    _listeners.clear();
  }
}
