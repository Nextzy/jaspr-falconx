import 'dart:async';
import 'dart:io';

import 'package:jaspr_falserver/jaspr_falserver.dart';
import 'package:test/test.dart';

void main() {
  group('validInternalCmsUrl', () {
    test('returns null for null, empty, and whitespace', () {
      expect(validInternalCmsUrl(null), isNull);
      expect(validInternalCmsUrl(''), isNull);
      expect(validInternalCmsUrl('  \n'), isNull);
    });

    test('trims a set URL', () {
      expect(
        validInternalCmsUrl(' http://directus.railway.internal:8055 '),
        'http://directus.railway.internal:8055',
      );
    });

    test('trims and strips one trailing slash', () {
      expect(
        validInternalCmsUrl(' http://directus.railway.internal:8055/ '),
        'http://directus.railway.internal:8055',
      );
    });

    test('returns the canonical form Uri prints', () {
      expect(
        validInternalCmsUrl('HTTP://u:p%2fss@Cms.Internal:8055/'),
        'http://u:p%2Fss@cms.internal:8055',
      );
      expect(
        validInternalCmsUrl('http://u:p%7ess@cms.internal:8055'),
        'http://u:p~ss@cms.internal:8055',
      );
    });

    test('drops a default port', () {
      expect(
        validInternalCmsUrl('http://u:p@cms.internal:80/'),
        'http://u:p@cms.internal',
      );
      expect(
        validInternalCmsUrl('https://cms.internal:443'),
        'https://cms.internal',
      );
      expect(
        validInternalCmsUrl('http://cms.internal:443'),
        'http://cms.internal:443',
      );
    });

    test('returns null for a URL without a scheme', () {
      expect(validInternalCmsUrl('directus.railway.internal:8055'), isNull);
    });

    test('returns null for a non-http scheme', () {
      expect(validInternalCmsUrl('ftp://x'), isNull);
    });
  });

  group('resolveServerCmsBaseUrl', () {
    const public = 'https://cms.example.com';
    const internal = 'http://directus.railway.internal:8055';

    test('unset internal URL gives public and skips the probe', () async {
      var calls = 0;
      final result = await resolveServerCmsBaseUrl(
        publicUrl: public,
        probe: (_) async {
          calls++;
          return true;
        },
      );
      expect(result, public);
      expect(calls, 0);
    });

    test('valid internal URL with a passing probe gives internal', () async {
      String? probed;
      final result = await resolveServerCmsBaseUrl(
        publicUrl: public,
        internalUrl: '$internal/',
        probe: (url) async {
          probed = url;
          return true;
        },
      );
      expect(result, internal);
      expect(probed, internal);
    });

    test('a failing probe gives public and logs once', () async {
      final logs = <String>[];
      final result = await resolveServerCmsBaseUrl(
        publicUrl: public,
        internalUrl: internal,
        probe: (_) async => false,
        log: logs.add,
      );
      expect(result, public);
      expect(logs, hasLength(1));
    });

    test('a throwing probe gives public and logs the reason', () async {
      final logs = <String>[];
      final result = await resolveServerCmsBaseUrl(
        publicUrl: public,
        internalUrl: internal,
        probe: (_) async => throw StateError('HTTP 503'),
        log: logs.add,
      );
      expect(result, public);
      expect(logs.single, contains('HTTP 503'));
      expect(logs.single, isNot(contains('CMS_INTERNAL_API_BASE_URL')));
    });

    test('malformed internal URL gives public and skips the probe', () async {
      var calls = 0;
      final result = await resolveServerCmsBaseUrl(
        publicUrl: public,
        internalUrl: 'directus.railway.internal:8055',
        probe: (_) async {
          calls++;
          return true;
        },
      );
      expect(result, public);
      expect(calls, 0);
    });
  });

  group('S3 log text', () {
    const password = 'S3CR3T-PASS';

    test(
      'a probe error that names the credentialed URL logs no password',
      () async {
        final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        // Read the request, then close without answering, so HttpClient throws
        // an HttpException that carries the request URI.
        final sub = server.listen((socket) {
          socket.listen((_) => socket.destroy(), onError: (_) {});
        });
        addTearDown(() async {
          await sub.cancel();
          await server.close();
        });

        final logs = <String>[];
        final url = await resolveServerCmsBaseUrl(
          publicUrl: 'https://cms.example.com',
          internalUrl: 'http://cms-user:$password@127.0.0.1:${server.port}',
          probe: pingOk,
          log: logs.add,
        );

        expect(url, 'https://cms.example.com');
        expect(logs, hasLength(1));
        expect(logs.single, isNot(contains(password)));
        expect(logs.single, isNot(contains('cms-user')));
      },
    );

    test('a thrown message keeps its text except the user info', () async {
      final logs = <String>[];
      await resolveServerCmsBaseUrl(
        publicUrl: 'https://cms.example.com',
        internalUrl: 'http://u:$password@cms.internal:8055',
        probe: (url) async => throw StateError('GET $url failed: HTTP 503'),
        log: logs.add,
      );
      expect(logs.single, contains('GET http://cms.internal:8055 failed'));
      expect(logs.single, contains('HTTP 503'));
      expect(logs.single, isNot(contains(password)));
    });

    test('an echoed URL loses a password whose escapes Uri rewrites', () async {
      for (final encoded in ['p%2fss', 'p%7ess', 'p%20ss', 'p%40ss']) {
        final logs = <String>[];
        await resolveServerCmsBaseUrl(
          publicUrl: 'https://cms.example.com',
          internalUrl: 'http://u:$encoded@cms.internal:8055',
          probe: (url) async => throw StateError('GET $url failed: HTTP 503'),
          log: logs.add,
        );
        final decoded = Uri.decodeComponent(encoded);
        expect(logs.single, contains('GET http://cms.internal:8055 failed'));
        expect(logs.single, isNot(contains(encoded)), reason: encoded);
        expect(logs.single, isNot(contains(decoded)), reason: encoded);
        expect(logs.single, isNot(contains(encoded.toUpperCase())));
      }
    });

    test('a probe that prints the decoded URL loses the password', () async {
      final logs = <String>[];
      await resolveServerCmsBaseUrl(
        publicUrl: 'https://cms.example.com',
        internalUrl: 'http://u:p%2fss@cms.internal:8055',
        probe: (url) async => throw StateError(Uri.decodeFull(url)),
        log: logs.add,
      );
      expect(logs.single, isNot(contains('p/ss')));
    });

    test(
      'a password with whitespace is redacted before whitespace folds',
      () async {
        for (final encoded in ['p%09ss', 'p%20%20ss', 'p%0Ass']) {
          final logs = <String>[];
          await resolveServerCmsBaseUrl(
            publicUrl: 'https://cms.example.com',
            internalUrl: 'http://u:$encoded@cms.internal:8055',
            probe: (url) async =>
                throw StateError('GET ${Uri.decodeFull(url)}'),
            log: logs.add,
          );
          final decoded = Uri.decodeComponent(encoded);
          expect(logs.single, contains('GET http://cms.internal:8055'));
          expect(logs.single, isNot(contains(decoded)), reason: encoded);
          expect(logs.single, isNot(contains(encoded)), reason: encoded);
          expect(logs.single, isNot(contains('u:p')), reason: encoded);
        }
      },
    );

    test('the returned internal URL keeps its user info', () async {
      final url = await resolveServerCmsBaseUrl(
        publicUrl: 'https://cms.example.com',
        internalUrl: 'http://u:$password@cms.internal:8055',
        probe: (_) async => true,
      );
      expect(url, 'http://u:$password@cms.internal:8055');
    });
  });

  group('pingOk', () {
    late HttpServer server;
    final open = <HttpResponse>[];

    tearDown(() async {
      for (final r in open) {
        unawaited(r.close().catchError((_) {}));
      }
      open.clear();
      await server.close(force: true);
    });

    test('returns true for a 200', () async {
      server = (await HttpServer.bind('127.0.0.1', 0))
        ..listen((req) {
          expect(req.uri.path, '/server/ping');
          unawaited((req.response..write('pong')).close());
        });
      expect(await pingOk('http://127.0.0.1:${server.port}'), isTrue);
    });

    test('throws for a non-200', () async {
      server = (await HttpServer.bind('127.0.0.1', 0))
        ..listen((req) {
          unawaited((req.response..statusCode = 503).close());
        });
      await expectLater(
        pingOk('http://127.0.0.1:${server.port}'),
        throwsStateError,
      );
    });

    test('gives up within about 2 s when the body never ends', () async {
      server = (await HttpServer.bind('127.0.0.1', 0))
        ..listen((req) {
          open.add(req.response);
          req.response
            ..bufferOutput = false
            ..headers.contentLength = 1000
            ..write('p');
        });
      final watch = Stopwatch()..start();
      await expectLater(
        pingOk('http://127.0.0.1:${server.port}'),
        throwsA(isA<TimeoutException>()),
      );
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 2500)));
    });
  });
}
