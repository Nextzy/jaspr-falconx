@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:jaspr_falstore/lib.dart';
import 'package:test/test.dart';
import 'package:universal_web/web.dart' as web;

const _key = 'theme';

web.Storage get _storage => web.window.localStorage;

JSObject get _jsObject => globalContext.getProperty<JSObject>('Object'.toJS);

/// A JS function that throws a native `DOMException`, as a blocked
/// `localStorage` getter does; a Dart `throw` would wrap it.
JSFunction _securityErrorThrower() => globalContext.callMethod<JSFunction>(
  'Function'.toJS,
  'throw new DOMException("blocked", "SecurityError");'.toJS,
);

class _MemoryOutput extends LogOutput {
  final lines = <String>[];

  @override
  void output(OutputEvent event) => lines.addAll(event.lines);
}

/// Makes `window.localStorage` throw, as a browser blocking site data does.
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
    ..setProperty('get'.toJS, _securityErrorThrower());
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
  const storage = KeyValueStorage.instance;
  late _MemoryOutput logs;

  setUp(() {
    logs = _MemoryOutput();
    Log.setup(output: logs, printer: SimplePrinter());
    _storage.clear();
  });

  tearDown(() => _storage.clear());

  test('available storage saves, loads, and deletes', () {
    expect(storage.save(_key, data: 'dark'), isTrue);
    expect(storage.load(_key), 'dark');
    expect(storage.loadSafe(_key, defaultData: 'light'), 'dark');

    storage.delete(key: _key);

    expect(storage.load(_key), isNull);
  });

  test(
    'F5 blocked storage: load, save, delete, and deleteAll do not throw',
    () {
      final original = _blockStorage();
      try {
        expect(storage.load(_key), isNull);
        expect(storage.loadSafe(_key, defaultData: 'light'), 'light');
        expect(storage.save(_key, data: 'dark'), isFalse);
        expect(() => storage.delete(key: _key), returnsNormally);
        expect(storage.deleteAll, returnsNormally);
      } finally {
        _restoreStorage(original);
      }
      expect(
        logs.lines.where(
          (line) => line.contains('localStorage is unavailable'),
        ),
        isNotEmpty,
      );
    },
  );
}
