import 'dart:io';

import 'package:jaspr_falmonitor/lib.dart';
import 'package:jaspr_falmonitor/src/sentry/url_scrubber.dart';
import 'package:sentry/sentry.dart';
import 'package:test/test.dart';

/// Encodes like Sentry's envelope writer, which falls back to `toString()`.
String _jsonOf(SentryEvent event) =>
    jsonEncode(event.toJson(), toEncodable: (object) => object.toString());

String _scrubbedText(String text) =>
    scrubEvent(SentryEvent(message: SentryMessage(text))).message!.formatted;

void main() {
  group('scrubUrl', () {
    test('scrubUrl cuts query and fragment', () {
      const cases = {
        'https://a.io/p?token=x#y': 'https://a.io/p',
        'https://a.io/p#reset=1': 'https://a.io/p',
        '/p?x=1': '/p',
        'https://a.io/p': 'https://a.io/p',
      };

      for (final MapEntry(key: url, value: expected) in cases.entries) {
        expect(scrubUrl(url), expected, reason: url);
      }
    });
  });

  group('scrubEvent', () {
    test('scrubEvent clears structured fields', () {
      final event = SentryEvent(
        request: SentryRequest(
          url: 'https://a.io/reset?token=x',
          queryString: 'token=x',
          fragment: 'code=y',
        ),
        breadcrumbs: [
          Breadcrumb(
            data: {
              'url': 'https://api.io/x?key=s',
              'from': '/a?email=e',
              'to': '/b#code=c',
              'http.query': 'key=s',
              'http.fragment': 'code=c',
              'method': 'GET',
            },
          ),
          Breadcrumb(data: {'to': Uri.parse('/reset?token=s')}),
        ],
      );

      final scrubbed = scrubEvent(event);

      expect(scrubbed.request!.url, 'https://a.io/reset');
      expect(scrubbed.request!.queryString, isNull);
      expect(scrubbed.request!.fragment, isNull);
      expect(scrubbed.breadcrumbs!.first.data, {
        'url': 'https://api.io/x',
        'from': '/a',
        'to': '/b',
        'method': 'GET',
      });
      expect(scrubbed.breadcrumbs!.last.data, {'to': '/reset'});
    });

    test('scrubEvent cuts URLs in free text', () {
      const leaked = 'uri=https://api.io/x?token=s';
      final event = SentryEvent(
        message: SentryMessage('failed $leaked', params: [leaked]),
        exceptions: [
          SentryException(
            type: 'DioException',
            value: 'DioException [bad response]: $leaked',
          ),
        ],
        breadcrumbs: [Breadcrumb(message: 'GET $leaked')],
        // ignore: deprecated_member_use, apps can still set extra.
        extra: {
          'detail': leaked,
          'nested': {
            'list': [leaked],
          },
        },
        contexts: Contexts()..['user_action'] = {'attributes': leaked},
      );

      final json = _jsonOf(scrubEvent(event));

      expect(json, isNot(contains('token=s')));
      expect(json, contains('uri=https://api.io/x'));
    });

    test('scrubEvent cuts URLs in transaction, tags, and fingerprint', () {
      const leaked = '/reset https://a.io/r?token=s';
      final event = SentryEvent(
        transaction: leaked,
        tags: {'screen': leaked},
        fingerprint: ['user_action', leaked],
      );

      final json = _jsonOf(scrubEvent(event));

      expect(json, isNot(contains('token=s')));
      expect(json, contains('https://a.io/r'));
    });

    test('scrubEvent scrubs the text of objects in free-text fields', () {
      final event = SentryEvent(
        message: SentryMessage(
          'm',
          params: [
            {'e': Exception('https://a.io/x?token=s')},
          ],
        ),
        // ignore: deprecated_member_use, apps can still set extra.
        extra: {'uri': Uri.parse('https://a.io/x?token=s')},
      );

      final json = _jsonOf(scrubEvent(event));

      expect(json, isNot(contains('token=s')));
      expect(json, contains('Exception: https://a.io/x'));
    });

    test('scrubEvent cuts the feedback URL and message', () {
      final event = SentryEvent(
        type: 'feedback',
        contexts: Contexts(
          feedback: SentryFeedback(
            message: 'see https://a.io/x?t=s',
            url: 'https://a.io/r?t=s',
          ),
        ),
      );

      final feedback = scrubEvent(event).contexts.feedback!;

      expect(feedback.message, 'see https://a.io/x');
      expect(feedback.url, 'https://a.io/r');
    });

    test('free-text URL match ends where the URL ends', () {
      const cases = {
        'HTTPS://A.io/x?token=s': 'HTTPS://A.io/x',
        'socket wss://ws.io/s?key=s closed': 'socket wss://ws.io/s closed',
        '{"u":"https://a.io/x?t=1","code":42}':
            '{"u":"https://a.io/x","code":42}',
        '<https://a.io/x?t=1>': '<https://a.io/x>',
        'see https://a.io/x?t=1) next': 'see https://a.io/x next',
      };

      for (final MapEntry(key: text, value: expected) in cases.entries) {
        expect(_scrubbedText(text), expected, reason: text);
      }
    });

    test('free-text URL match keeps no part of a query', () {
      const cases = {
        'https://api.io/users?filter[email]=a@b.io&token=s': ['email', 'token'],
        'https://a.io/x?a[]=1&token=s': ['token'],
        'https://g.io/v?fields=items(id),next&key=s': ['key='],
        'https://a.io/cb#state={x}&access_token=s': ['access_token'],
        'https://a.io/x?ids=1,2&token=s': ['token'],
        'https://a.io/x?q=f(a))&token=s': ['token'],
        "https://a.io/x?n='a'&token=s": ['token'],
        'https://a.io/x?a=`b`&token=s': ['token'],
      };

      for (final MapEntry(key: text, value: secrets) in cases.entries) {
        final scrubbed = _scrubbedText(text);
        for (final secret in secrets) {
          expect(scrubbed, isNot(contains(secret)), reason: text);
        }
      }
    });

    test('scrub keeps an event without URLs', () {
      final event = SentryEvent(
        message: SentryMessage('User action: Click on buy'),
        exceptions: [SentryException(type: 'StateError', value: 'Bad state')],
        breadcrumbs: [
          Breadcrumb(message: 'Click: buy', data: {'action': 'click'}),
        ],
        // ignore: deprecated_member_use, apps can still set extra.
        extra: {
          'count': 2,
          'tags': ['a', 'b'],
        },
        contexts: Contexts(
          device: SentryDevice(name: 'phone'),
          runtimes: [SentryRuntime(name: 'dart')],
        )..['user_action'] = {'screen': 'home', 'at': DateTime.utc(2026)},
        request: SentryRequest(url: 'https://a.io/p', method: 'GET'),
      );
      final before = _jsonOf(event);

      final scrubbed = scrubEvent(event);

      expect(_jsonOf(scrubbed), before);
      expect(scrubbed.contexts.device?.name, 'phone');
      expect(scrubbed.contexts.runtimes.single.name, 'dart');
    });
  });

  group('SentryHandler beforeSend', () {
    late HttpServer sentryServer;
    late int envelopeCount;
    late String dsn;

    setUp(() async {
      envelopeCount = 0;
      sentryServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
        ..listen((request) async {
          envelopeCount++;
          await request.drain<void>();
          await request.response.close();
        });
      dsn = 'http://public@127.0.0.1:${sentryServer.port}/1';
    });

    tearDown(() async {
      await Sentry.close();
      await sentryServer.close(force: true);
    });

    test('app beforeSend runs after the scrub', () async {
      String? seenValue;
      await SentryHandler.instance.initial(
        SentryAnalyticOption(
          dns: dsn,
          beforeSend: (event, hint) {
            seenValue = event.exceptions!.single.value;
            return event;
          },
        ),
      );

      await Sentry.captureException(Exception('uri=https://api.io/x?token=s'));

      expect(seenValue, 'Exception: uri=https://api.io/x');
      expect(envelopeCount, 1);
    });

    test('app beforeSend returning null drops the event', () async {
      await SentryHandler.instance.initial(
        SentryAnalyticOption(dns: dsn, beforeSend: (event, hint) => null),
      );

      await Sentry.captureException(Exception('boom'));

      expect(envelopeCount, 0);
    });
  });
}
