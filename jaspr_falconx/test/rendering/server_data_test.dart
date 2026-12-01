import 'dart:io';

import 'package:jaspr/jaspr.dart';
import 'package:jaspr_falconx/jaspr_falconx.dart';
import 'package:jaspr_test/server_test.dart';
import 'package:test/fake.dart';

/// Collects what is written to `stdout` or `stderr` inside
/// [IOOverrides.runZoned].
class _CapturedOutput extends Fake implements Stdout {
  final lines = <String>[];

  @override
  void writeln([Object? object = '']) => lines.add('$object');
}

// A non-empty body keeps the empty-body form out of the test; `{}` trips
// `empty_container_bodies`.
class _Thing {
  final label = 'thing';
}

void main() {
  testServer('renders builder on success', (tester) async {
    tester.pumpComponent(
      ServerData<String>(
        load: () async => Result.success('hi'),
        builder: (_, d) => Component.text('data:$d'),
        errorBuilder: (_, e) => const Component.text('err'),
      ),
    );
    final r = await tester.request('/');
    expect(r.body, contains('data:hi'));
    expect(r.headers['cache-control'], isNull);
  });

  testServer('renders errorBuilder and no-store on failure', (tester) async {
    tester.pumpComponent(
      ServerData<String>(
        load: () async => Result.failure(
          const DomainLayerException(type: SystemErrorType.unexpected),
        ),
        builder: (_, d) => const Component.text('data'),
        errorBuilder: (_, e) => const Component.text('err'),
      ),
    );
    final r = await tester.request('/');
    expect(r.body, contains('err'));
    expect(r.headers['cache-control'], 'no-store');
  });

  testServer('renders errorBuilder and no-store when load throws', (
    tester,
  ) async {
    tester.pumpComponent(
      ServerData<String>(
        load: () async => throw StateError('boom'),
        builder: (_, d) => const Component.text('data'),
        errorBuilder: (_, e) => const Component.text('err'),
      ),
    );
    final r = await tester.request('/');
    expect(r.body, contains('err'));
    expect(r.headers['cache-control'], 'no-store');
  });

  testServer('keeps a thrown non-Exception object on the error', (
    tester,
  ) async {
    final thrown = _Thing();
    CommonException? seen;
    tester.pumpComponent(
      ServerData<String>(
        // The test needs a thrown object that is neither Exception nor Error.
        // ignore: only_throw_errors
        load: () async => throw thrown,
        builder: (_, d) => const Component.text('data'),
        errorBuilder: (_, e) {
          seen = e;
          return const Component.text('err');
        },
      ),
    );
    await tester.request('/');
    expect(seen?.originalException, same(thrown));
    expect(seen?.type, SystemErrorType.unknown);
    expect(seen?.stackTrace, isNotNull);
    expect(seen?.userMessage, isNull);
  });

  testServer('keeps the type of a thrown FormatException', (tester) async {
    CommonException? seen;
    tester.pumpComponent(
      ServerData<String>(
        load: () async => throw const FormatException('bad'),
        builder: (_, d) => const Component.text('data'),
        errorBuilder: (_, e) {
          seen = e;
          return const Component.text('err');
        },
      ),
    );
    await tester.request('/');
    expect(seen?.type, InputErrorType.invalidFormat);
    expect(seen?.userMessage, isNull);
    expect(seen?.originalException, isA<FormatException>());
  });

  testServer('keeps the NetworkException of a thrown DioException', (
    tester,
  ) async {
    final options = RequestOptions(path: '/post');
    CommonException? seen;
    tester.pumpComponent(
      ServerData<String>(
        load: () async => throw DioException.badResponse(
          statusCode: 404,
          requestOptions: options,
          response: Response<dynamic>(requestOptions: options, statusCode: 404),
        ),
        builder: (_, d) => const Component.text('data'),
        errorBuilder: (_, e) {
          seen = e;
          return const Component.text('err');
        },
      ),
    );
    await tester.request('/');
    expect(seen, isA<NetworkException>());
    expect((seen! as NetworkException).statusCode, 404);
    expect(pageErrorStatus(seen!), 404);
  });

  testServer('passes a thrown CommonException to errorBuilder unchanged', (
    tester,
  ) async {
    tester.pumpComponent(
      ServerData<String>(
        load: () async => throw const CommonException(
          type: SystemErrorType.unexpected,
          userMessage: 'try later',
        ),
        builder: (_, d) => const Component.text('data'),
        errorBuilder: (_, e) => Component.text('err:${e.userMessage}'),
      ),
    );
    final r = await tester.request('/');
    expect(r.body, contains('err:try later'));
  });

  testServer('logs a failed load to stderr', (tester) async {
    tester.pumpComponent(
      ServerData<String>(
        load: () async => Result.failure(
          const DomainLayerException(
            type: SystemErrorType.unexpected,
            developerMessage: 'cms down',
          ),
        ),
        builder: (_, d) => const Component.text('data'),
        errorBuilder: (_, e) => const Component.text('err'),
      ),
    );
    final captured = _CapturedOutput();
    await IOOverrides.runZoned(
      () => tester.request('/'),
      stderr: () => captured,
    );
    expect(captured.lines, hasLength(1));
    expect(captured.lines.single, contains('ServerData<String> load failed'));
    expect(captured.lines.single, contains('cms down'));
  });

  testServer('quietWhen logs one info line without a stack trace', (
    tester,
  ) async {
    tester.pumpComponent(
      ServerData<String>(
        load: () async => Result.failure(
          DomainLayerException(
            type: SystemErrorType.unexpected,
            developerMessage: 'post not found',
            stackTrace: StackTrace.fromString('#0 frame_marker (a.dart:1:1)'),
          ),
        ),
        quietWhen: (error) => true,
        builder: (_, d) => const Component.text('data'),
        errorBuilder: (_, e) => const Component.text('err'),
      ),
    );
    final info = _CapturedOutput();
    final errors = _CapturedOutput();
    final r = await IOOverrides.runZoned(
      () => tester.request('/'),
      stdout: () => info,
      stderr: () => errors,
    );
    expect(errors.lines, isEmpty);
    expect(info.lines, hasLength(1));
    final line = info.lines.single;
    expect(line, startsWith('[INFO]'));
    expect(line, contains('ServerData<String> load failed'));
    expect(line, contains('DomainLayerException'));
    expect(line, contains('post not found'));
    expect(line, isNot(contains('frame_marker')));
    expect(line, isNot(contains('\n')));
    expect(r.body, contains('err'));
    expect(r.headers['cache-control'], 'no-store');
  });

  testServer('quietWhen keeps a multi-line message on one line', (
    tester,
  ) async {
    tester.pumpComponent(
      ServerData<String>(
        load: () async => Result.failure(
          const DomainLayerException(
            type: SystemErrorType.unexpected,
            developerMessage: 'first line\r\nsecond line\nthird line',
          ),
        ),
        quietWhen: (error) => true,
        builder: (_, d) => const Component.text('data'),
        errorBuilder: (_, e) => const Component.text('err'),
      ),
    );
    final info = _CapturedOutput();
    await IOOverrides.runZoned(() => tester.request('/'), stdout: () => info);
    expect(info.lines, hasLength(1));
    final line = info.lines.single;
    expect(line, isNot(contains('\n')));
    expect(line, isNot(contains('\r')));
    expect(line, contains('first line second line third line'));
  });

  testServer('quietWhen false keeps the error log', (tester) async {
    tester.pumpComponent(
      ServerData<String>(
        load: () async => Result.failure(
          const DomainLayerException(
            type: SystemErrorType.unexpected,
            developerMessage: 'cms down',
          ),
        ),
        quietWhen: (error) => false,
        builder: (_, d) => const Component.text('data'),
        errorBuilder: (_, e) => const Component.text('err'),
      ),
    );
    final captured = _CapturedOutput();
    await IOOverrides.runZoned(
      () => tester.request('/'),
      stderr: () => captured,
    );
    expect(captured.lines.single, startsWith('[ERROR]'));
  });

  testServer('does not log a successful load', (tester) async {
    tester.pumpComponent(
      ServerData<String>(
        load: () async => Result.success('hi'),
        builder: (_, d) => Component.text('data:$d'),
        errorBuilder: (_, e) => const Component.text('err'),
      ),
    );
    final info = _CapturedOutput();
    final errors = _CapturedOutput();
    await IOOverrides.runZoned(
      () => tester.request('/'),
      stdout: () => info,
      stderr: () => errors,
    );
    expect(info.lines, isEmpty);
    expect(errors.lines, isEmpty);
  });

  testServer('requestHeader is null when the header is absent', (tester) async {
    tester.pumpComponent(
      Builder(
        builder: (context) =>
            Component.text('al:${requestHeader(context, 'Accept-Language')}'),
      ),
    );
    final r = await tester.request('/');
    expect(r.body, contains('al:null'));
  });

  testServer('setResponseStatus sets the response status code', (tester) async {
    tester.pumpComponent(
      Builder(
        builder: (context) {
          setResponseStatus(context, 404);
          return const Component.text('gone');
        },
      ),
    );
    final r = await tester.request('/');
    expect(r.statusCode, 404);
    expect(r.body, contains('gone'));
  });

  testServer('markNotCacheable sets cache-control no-store', (tester) async {
    tester.pumpComponent(
      Builder(
        builder: (context) {
          markNotCacheable(context);
          return const Component.text('partial');
        },
      ),
    );
    final r = await tester.request('/');
    expect(r.statusCode, 200);
    expect(r.headers['cache-control'], 'no-store');
    expect(r.body, contains('partial'));
  });

  testServer('setResponseHeader sets a response header', (tester) async {
    tester.pumpComponent(
      Builder(
        builder: (context) {
          setResponseStatus(context, 503);
          setResponseHeader(context, 'retry-after', '60');
          return const Component.text('later');
        },
      ),
    );
    final r = await tester.request('/');
    expect(r.statusCode, 503);
    expect(r.headers['retry-after'], '60');
  });

  test('logServerInfo writes one line to stdout and none to stderr', () {
    final info = _CapturedOutput();
    final errors = _CapturedOutput();
    IOOverrides.runZoned(
      () => logServerInfo('post not found'),
      stdout: () => info,
      stderr: () => errors,
    );
    expect(info.lines, ['[INFO] post not found']);
    expect(errors.lines, isEmpty);
  });

  test('logServerError writes the message, error, and stack trace', () {
    final captured = _CapturedOutput();
    IOOverrides.runZoned(
      () => logServerError(
        'load failed',
        error: StateError('boom'),
        stackTrace: StackTrace.fromString('#0 here'),
      ),
      stderr: () => captured,
    );
    expect(captured.lines.single, startsWith('[ERROR] load failed'));
    expect(captured.lines.single, contains('Bad state: boom'));
    expect(captured.lines.single, contains('#0 here'));
  });

  test('logServerError prints a stack trace the error already has once', () {
    final trace = StackTrace.fromString('#0 inside');
    final captured = _CapturedOutput();
    IOOverrides.runZoned(
      () => logServerError(
        'load failed',
        error: DomainLayerException(
          type: SystemErrorType.unexpected,
          stackTrace: trace,
        ),
        stackTrace: trace,
      ),
      stderr: () => captured,
    );
    expect('#0 inside'.allMatches(captured.lines.single), hasLength(1));
  });
}
