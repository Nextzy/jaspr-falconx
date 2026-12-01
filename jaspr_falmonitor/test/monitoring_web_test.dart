@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:jaspr_falmonitor/lib.dart';
import 'package:jaspr_falmonitor/src/device_identity.dart';
import 'package:sentry/sentry.dart';
import 'package:test/test.dart';
import 'package:universal_web/web.dart' as web;

const _storageKey = 'monitoring_device_id';
const _stored4xId = '0123456789abcdef0123456789abcdef';
const _sentry = SentryAnalyticOption(dns: 'http://public@127.0.0.1:9/1');

web.Storage get _storage => web.window.localStorage;

JSObject get _jsObject => globalContext.getProperty<JSObject>('Object'.toJS);

Future<void> _init() => Future.value(Monitoring.init<void>(sentry: _sentry));

Future<String?> _sentryUserId() async {
  String? id;
  await Sentry.configureScope((scope) => id = scope.user?.id);
  return id;
}

var _storageAccessCount = 0;

JSAny? _throwSecurityError() {
  _storageAccessCount++;
  throw StateError('SecurityError: blocked');
}

class _MemoryOutput extends LogOutput {
  final lines = <String>[];

  @override
  void output(OutputEvent event) => lines.addAll(event.lines);
}

/// Makes `window.localStorage` throw and count each access, as a browser
/// blocking site data throws.
///
/// Returns the original descriptor to pass to [_restoreStorage].
JSAny? _blockStorage() {
  final window = web.window as JSObject;
  final original = _jsObject.callMethod<JSAny?>(
    'getOwnPropertyDescriptor'.toJS,
    window,
    'localStorage'.toJS,
  );
  final throwing = JSObject()
    ..setProperty('configurable'.toJS, true.toJS)
    ..setProperty('get'.toJS, _throwSecurityError.toJS);
  _jsObject.callMethod<JSAny?>(
    'defineProperty'.toJS,
    window,
    'localStorage'.toJS,
    throwing,
  );
  return original;
}

void _restoreStorage(JSAny? descriptor) {
  _jsObject.callMethod<JSAny?>(
    'defineProperty'.toJS,
    web.window as JSObject,
    'localStorage'.toJS,
    descriptor,
  );
}

void main() {
  late _MemoryOutput logs;

  setUp(() {
    logs = _MemoryOutput();
    Log.setup(output: logs, printer: SimplePrinter());
    _storageAccessCount = 0;
    _storage.clear();
    Monitoring.reset();
  });

  tearDown(() async {
    await Sentry.close();
    _storage.clear();
  });

  test('no storage access before consent', () async {
    final original = _blockStorage();
    try {
      await _init();
    } finally {
      _restoreStorage(original);
    }

    expect(_storageAccessCount, 0);
    expect(isDeviceId(Monitoring.userDeviceId), isTrue);
    expect(await _sentryUserId(), Monitoring.userDeviceId);
  });

  test('grant adopts a stored 4.x id', () async {
    _storage.setItem(_storageKey, _stored4xId);
    await _init();
    expect(Monitoring.userDeviceId, isNot(_stored4xId));

    await Monitoring.grantStorageConsent();

    expect(Monitoring.userDeviceId, _stored4xId);
    expect(await _sentryUserId(), _stored4xId);
  });

  test('grant writes the session id when none is stored', () async {
    await _init();
    final sessionId = Monitoring.userDeviceId;

    await Monitoring.grantStorageConsent();

    expect(_storage.getItem(_storageKey), sessionId);
    expect(Monitoring.userDeviceId, sessionId);
  });

  test('revoke deletes and rotates', () async {
    await _init();
    await Monitoring.grantStorageConsent();
    final grantedId = Monitoring.userDeviceId;

    await Monitoring.revokeStorageConsent();

    expect(_storage.getItem(_storageKey), isNull);
    expect(Monitoring.userDeviceId, isNot(grantedId));
    expect(isDeviceId(Monitoring.userDeviceId), isTrue);
    expect(await _sentryUserId(), Monitoring.userDeviceId);
  });

  test('grant before init applies at init', () async {
    _storage.setItem(_storageKey, _stored4xId);

    await Monitoring.grantStorageConsent();
    await _init();

    expect(Monitoring.userDeviceId, _stored4xId);
    expect(await _sentryUserId(), _stored4xId);
  });

  test('grant is idempotent after revoke', () async {
    await _init();
    await Monitoring.grantStorageConsent();
    await Monitoring.revokeStorageConsent();

    await Monitoring.grantStorageConsent();
    final regrantedId = Monitoring.userDeviceId;
    await Monitoring.grantStorageConsent();

    expect(Monitoring.userDeviceId, regrantedId);
    expect(_storage.getItem(_storageKey), regrantedId);
  });

  test('F4 blocked storage: init completes and handlers start', () async {
    final original = _blockStorage();
    try {
      await Monitoring.grantStorageConsent();
      await _init();
      await Monitoring.revokeStorageConsent();
      await Monitoring.grantStorageConsent();
    } finally {
      _restoreStorage(original);
    }

    expect(Sentry.isEnabled, isTrue);
    expect(
      logs.lines.where((line) => line.contains('localStorage is unavailable')),
      isNotEmpty,
    );
    expect(isDeviceId(Monitoring.userDeviceId), isTrue);
    expect(await _sentryUserId(), Monitoring.userDeviceId);
  });
}
