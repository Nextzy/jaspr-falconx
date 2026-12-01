import 'package:jaspr_falconnect/lib.dart';
import 'package:test/test.dart';

Future<void> _settle() => Future<void>.delayed(Duration.zero);

/// Fetches on key `k` and expects the new call to be listened to and to win.
Future<void> _expectFreshFetch(ResultStreamFetcherList list) async {
  var newCallListened = false;
  final fresh = list.fetchStream<int>(
    key: 'k',
    call: Stream.fromFuture(Future.value(Result.success(2)))
        .doOnListen(() => newCallListened = true),
  );
  final states = await fresh.toList();

  expect(newCallListened, isTrue);
  expect(states.last.isSuccess, isTrue);
  expect(states.last.data, 2);
}

void main() {
  test('F1 fetch right after closeSync starts a new fetch', () async {
    final pending = Completer<Result<int>>();
    final list = ResultStreamFetcherList()
      ..fetchFuture<int>(key: 'k', call: pending.future)
      ..closeSync();

    await _expectFreshFetch(list);
  });

  group('F1 fetch right after a fetcher closed itself starts a new fetch', () {
    late StreamController<Result<int>> first;
    late ResultStreamFetcherList list;

    setUp(() {
      first = StreamController<Result<int>>(sync: true);
      list = ResultStreamFetcherList()
        ..fetchStream<int>(key: 'k', call: first.stream);
    });

    test('when its call ends', () async {
      unawaited(first.close());

      await _expectFreshFetch(list);
    });

    test('when its call fails', () async {
      first.add(
        Result.failure(
          const DataLayerException(type: SystemErrorType.unexpected),
        ),
      );

      await _expectFreshFetch(list);
    });
  });

  test('close completes on a fetcher whose stream was never listened to', () {
    final closing = ResultStreamFetcher<int>().close();

    expect(closing.timeout(const Duration(seconds: 1)), completes);
  });

  group('ResultStreamFetcher.fetch', () {
    late StreamController<Result<int>> first;
    late StreamController<Result<int>> second;
    late ResultStreamFetcher<int> fetcher;
    late List<ComponentState<int?>> events;

    setUp(() {
      first = StreamController<Result<int>>();
      second = StreamController<Result<int>>();
      fetcher = ResultStreamFetcher<int>();
      events = [];
      fetcher.stream.listen(events.add, onError: (Object _) {});
    });

    // The test's own controllers: `close()` waits for a first listener.
    tearDown(() {
      unawaited(first.close());
      unawaited(second.close());
    });

    test('F2 second fetch cancels the first', () async {
      fetcher
        ..fetch(first.stream)
        ..fetch(second.stream);
      await _settle();

      expect(first.hasListener, isFalse);
      expect(second.hasListener, isTrue);

      await fetcher.close();

      expect(second.hasListener, isFalse);
    });

    test('throws once close has started', () async {
      final closing = fetcher.close();

      expect(() => fetcher.fetch(first.stream), throwsStateError);
      expect(first.hasListener, isFalse);

      await closing;
    });

    test('F2 the first call finishing leaves the second fetch open', () async {
      fetcher
        ..fetch(first.stream)
        ..fetch(second.stream);
      await first.close();
      await _settle();

      expect(fetcher.isClose, isFalse);

      second.add(Result.success(2));
      await _settle();

      expect(events.where((s) => s.isSuccess).map((s) => s.data), [2]);
    });
  });
}
