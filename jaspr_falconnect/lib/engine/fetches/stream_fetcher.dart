import 'package:jaspr_falconnect/lib.dart';

class ResultStreamFetcher<T> {
  ResultStreamFetcher([StreamController<ComponentState<T?>>? controller])
    : _streamController = controller ?? StreamController<ComponentState<T?>>();

  final StreamController<ComponentState<T?>> _streamController;
  StreamSubscription<Result<T>>? _streamSubscription;

  // Set before the first await so `removeWhere(isClose)` sees a close at once.
  bool _isClosing = false;

  Stream<ComponentState<T?>> get stream => _streamController.stream;

  bool get isClose => _isClosing || _streamController.isClosed;

  T? _data;

  /// Listens to [call] and emits its states; a previous [call] is cancelled, so
  /// the latest fetch wins.
  ///
  /// Throws a [StateError] once [close] has started.
  Stream<ComponentState<T?>> fetch(Stream<Result<T>> call) {
    if (_isClosing) throw StateError('ResultStreamFetcher is closed');
    _cancelPrevious();
    _streamController.add(ComponentState.loading(_data));
    _streamSubscription = call.listen(
      (result) {
        result.when(
          (data) {
            _data = data;
            _streamController.add(ComponentState.success(_data));
          },
          (exception, stackTrace) {
            _streamController.addError(exception, stackTrace);
            unawaited(close());
          },
        );
      },
      onDone: close,
      onError: (Object error, StackTrace? stackTrace) {
        _streamController.addError(error, stackTrace);
        unawaited(close());
      },
    );
    return _streamController.stream;
  }

  void _cancelPrevious() {
    final previous = _streamSubscription;
    if (previous == null) return;
    unawaited(
      previous.cancel().catchError(
        (Object error, StackTrace stackTrace) => Log.w(
          'Cancelling the previous call failed',
          error: error,
          stackTrace: stackTrace,
        ),
      ),
    );
  }

  Future<void> close() async {
    _isClosing = true;
    _data = null;
    await _streamSubscription?.cancel();
    final closing = _streamController.close();
    // A single-subscription controller completes `close()` only once someone
    // listened, so awaiting it would hang on a stream nobody read.
    if (_streamController.hasListener || _streamController.stream.isBroadcast) {
      await closing;
    }
  }
}
