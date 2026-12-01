import 'package:jaspr_falconx/jaspr_falconx.dart';
import 'package:test/test.dart';

class _U extends FalUsecase {
  _U();
}

void main() {
  test('maps a thrown Exception to DomainLayerException', () async {
    final r = await _U().runDomainCatching<int>(
      () async => throw Exception('x'),
    );
    expect(r.isFailure, isTrue);
    expect(r.exception, isA<DomainLayerException>());
  });

  test('keeps a thrown CommonException', () async {
    const e = DomainLayerException(type: SystemErrorType.unexpected);
    final r = await _U().runDomainCatching<int>(() async => throw e);
    expect(r.exception, same(e));
  });

  group(
    'runDomainCatching wraps any other thrown object by toException type',
    () {
      final cases = <(String, Never Function(), Object)>[
        (
          'FormatException',
          () => throw const FormatException('x'),
          InputErrorType.invalidFormat,
        ),
        ('StateError', () => throw StateError('boom'), SystemErrorType.system),
        ('Exception', () => throw Exception('x'), SystemErrorType.unknown),
        ('Error', () => throw AssertionError('x'), SystemErrorType.unexpected),
      ];
      for (final (name, thrower, expected) in cases) {
        test(
          '$name keeps the layer class and leaves userMessage null',
          () async {
            final r = await _U().runDomainCatching<int>(() async => thrower());
            expect(r.exception, isA<DomainLayerException>());
            expect(r.exception.type, expected);
            expect(r.exception.userMessage, isNull);
          },
        );
      }
    },
  );

  test('runDomainCatching keeps the thrown object and its stack', () async {
    final error = StateError('boom');
    final r = await _U().runDomainCatching<int>(() async => throw error);
    expect(r.exception.originalException, same(error));
    expect(r.exception.stackTrace, isNotNull);
  });

  test('requiredResultData keeps a rethrown 404 a NetworkException', () {
    expect(
      () => _U().requiredResultData<String>(
        Result<String?>.failure(const NetworkNotFoundException()),
        type: 'post',
      ),
      throwsA(
        isA<NetworkException>()
            .having((e) => e.statusCode, 'statusCode', 404)
            .having((e) => e.type, 'type', 'post'),
      ),
    );
  });

  test('passes a success through', () async {
    final r = await _U().runDomainCatching<int>(() async => Result.success(1));
    expect(r.value, 1);
  });

  test('requiredResultData rejects null', () {
    expect(
      () => _U().requiredResultData<int>(Result.success(null)),
      throwsA(isA<CommonException>()),
    );
  });

  test('requiredResultData answers 404 for null data', () {
    expect(
      () => _U().requiredResultData<String>(Result<String?>.success(null)),
      throwsA(isA<CommonException>().having(pageErrorStatus, 'status', 404)),
    );
  });

  test('requiredResultData answers 404 for typed null data', () {
    expect(
      () => _U().requiredResultData<String>(
        Result<String?>.success(null),
        type: 'post',
      ),
      throwsA(
        isA<CommonException>()
            .having((e) => e.type, 'type', 'post')
            .having(pageErrorStatus, 'status', 404),
      ),
    );
  });

  test('requiredResultData keeps the 404 of a typed failure', () {
    expect(
      () => _U().requiredResultData<String>(
        Result<String?>.failure(const NetworkNotFoundException()),
        type: 'post',
      ),
      throwsA(
        isA<CommonException>()
            .having((e) => e.type, 'type', 'post')
            .having(pageErrorStatus, 'status', 404),
      ),
    );
  });

  test('requiredResultData rejects a failed validator', () {
    expect(
      () => _U().requiredResultData<int>(
        Result.success(1),
        validator: (v) => v > 1,
      ),
      throwsA(isA<CommonException>()),
    );
  });

  test('requiredFutureResultData returns the value', () async {
    expect(
      await _U().requiredFutureResultData<int>(Future.value(Result.success(7))),
      7,
    );
  });
}
