import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:jaspr_falserver/jaspr_falserver.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

Handler wrap(
  Future<Iterable<SitemapUrl>> Function() load, {
  Duration cacheFor = const Duration(minutes: 10),
  DateTime Function()? now,
}) => sitemapMiddleware(load, cacheFor: cacheFor, now: now ?? DateTime.now)(
  (_) => Response.notFound('inner'),
);

Request get(String url, {String method = 'GET'}) =>
    Request(method, Uri.parse(url));

void main() {
  group('renderSitemap', () {
    test('writes loc, lastmod and alternates, escaped', () {
      final xml = renderSitemap([
        SitemapUrl(
          loc: 'https://mangmee.finance/th/blogs/a&b',
          alternates: {
            'th': 'https://mangmee.finance/th/blogs/a&b',
            'en': 'https://mangmee.finance/en/blogs/a&b',
          },
          lastModified: DateTime.utc(2026, 11, 2, 23),
        ),
      ]);
      expect(xml, startsWith('<?xml version="1.0" encoding="UTF-8"?>'));
      expect(
        xml,
        contains(
          '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" '
          'xmlns:xhtml="http://www.w3.org/1999/xhtml">',
        ),
      );
      expect(
        xml,
        contains('<loc>https://mangmee.finance/th/blogs/a&amp;b</loc>'),
      );
      expect(xml, contains('<lastmod>2026-11-02</lastmod>'));
      expect(
        xml,
        contains(
          '<xhtml:link rel="alternate" hreflang="en" '
          'href="https://mangmee.finance/en/blogs/a&amp;b"/>',
        ),
      );
    });

    test('escapes < > quotes and apostrophes', () {
      final xml = renderSitemap([const SitemapUrl(loc: 'https://x/<a>"b\'c')]);
      expect(xml, contains('<loc>https://x/&lt;a&gt;&quot;b&apos;c</loc>'));
    });

    test('omits lastmod and alternates when absent', () {
      final xml = renderSitemap([const SitemapUrl(loc: 'https://x/th')]);
      expect(xml, isNot(contains('lastmod')));
      expect(xml, isNot(contains('xhtml:link')));
    });
  });

  group('sitemapMiddleware', () {
    test('serves xml on GET and HEAD', () async {
      final ok = await wrap(
        () async => [const SitemapUrl(loc: 'https://x/th')],
      )(get('http://x/sitemap.xml'));
      expect(ok.statusCode, 200);
      expect(ok.headers['content-type'], 'application/xml; charset=utf-8');
      expect(await ok.readAsString(), contains('<loc>https://x/th</loc>'));
      expect(ok.headers.containsKey('cache-control'), isFalse);

      final head = await wrap(() async => [])(
        get('http://x/sitemap.xml', method: 'HEAD'),
      );
      expect(head.statusCode, 200);
    });

    test('passes other paths and methods through', () async {
      expect((await wrap(() async => [])(get('http://x/th'))).statusCode, 404);
      final post = await wrap(() async => [])(
        get('http://x/sitemap.xml', method: 'POST'),
      );
      expect(post.statusCode, 404);
    });

    test('answers 503 with retry-after when load throws', () async {
      final down = await wrap(() async => throw StateError('cms down'))(
        get('http://x/sitemap.xml'),
      );
      expect(down.statusCode, 503);
      expect(down.headers['retry-after'], '60');
    });

    test('writes exactly one stderr line for a multi-line error', () async {
      final sink = _CaptureStdout();
      await IOOverrides.runZoned(() async {
        await wrap(() async => throw StateError('cms\ndown'))(
          get('http://x/sitemap.xml'),
        );
      }, stderr: () => sink);
      final lines = const LineSplitter().convert(sink.text);
      expect(lines, hasLength(1));
      expect(lines.single, contains('cms down'));
    });

    group('cache', () {
      test('P1 one load per TTL', () async {
        var loads = 0;
        final handler = wrap(() async {
          loads++;
          return [const SitemapUrl(loc: 'https://x/th')];
        });
        for (var i = 0; i < 7; i++) {
          final response = await handler(get('http://x/sitemap.xml'));
          expect(response.statusCode, 200);
          expect(await response.readAsString(), contains('https://x/th'));
        }
        expect(loads, 1);
      });

      test('P1 concurrent misses share one load', () async {
        var loads = 0;
        final gate = Completer<void>();
        final handler = wrap(() async {
          loads++;
          await gate.future;
          return [const SitemapUrl(loc: 'https://x/th')];
        });
        final pending = [
          for (var i = 0; i < 3; i++)
            Future.sync(() => handler(get('http://x/sitemap.xml'))),
        ];
        await Future<void>.delayed(Duration.zero);
        gate.complete();
        final responses = await Future.wait(pending);
        expect(responses.map((response) => response.statusCode), [
          200,
          200,
          200,
        ]);
        expect(loads, 1);
      });

      test('P1 HEAD uses the cached length without rendering', () async {
        final urls = _CountingUrls([const SitemapUrl(loc: 'https://x/th')]);
        final handler = wrap(() async => urls);
        final ok = await handler(get('http://x/sitemap.xml'));
        final bytes = await ok.read().expand((chunk) => chunk).toList();
        expect(urls.iterations, 1);

        final head = await handler(get('http://x/sitemap.xml', method: 'HEAD'));
        expect(head.statusCode, 200);
        expect(head.headers['content-type'], 'application/xml; charset=utf-8');
        expect(head.headers['content-length'], '${bytes.length}');
        expect(await head.read().expand((chunk) => chunk).toList(), isEmpty);
        expect(urls.iterations, 1);
      });

      test('P1 cold HEAD loads once and sizes the later GET', () async {
        var loads = 0;
        final handler = wrap(() async {
          loads++;
          return [const SitemapUrl(loc: 'https://x/th')];
        });
        final head = await handler(get('http://x/sitemap.xml', method: 'HEAD'));
        expect(head.statusCode, 200);
        expect(await head.read().expand((chunk) => chunk).toList(), isEmpty);
        final ok = await handler(get('http://x/sitemap.xml'));
        final bytes = await ok.read().expand((chunk) => chunk).toList();
        expect(head.headers['content-length'], '${bytes.length}');
        expect(loads, 1);
      });

      test(
        'P1 cacheFor zero loads again for each sequential request',
        () async {
          var loads = 0;
          final handler = wrap(() async {
            loads++;
            return <SitemapUrl>[];
          }, cacheFor: Duration.zero);
          for (var i = 0; i < 3; i++) {
            await handler(get('http://x/sitemap.xml'));
          }
          expect(loads, 3);
        },
      );

      test('P1 failed load is not cached', () async {
        var loads = 0;
        final handler = wrap(() async {
          loads++;
          if (loads == 1) throw StateError('cms down');
          return [const SitemapUrl(loc: 'https://x/th')];
        });
        final down = await handler(get('http://x/sitemap.xml'));
        expect(down.statusCode, 503);
        expect(down.headers['retry-after'], '60');
        final up = await handler(get('http://x/sitemap.xml'));
        expect(up.statusCode, 200);
        expect(loads, 2);
      });

      test('P1 load that throws before returning is not cached', () async {
        var loads = 0;
        final handler = wrap(() {
          loads++;
          if (loads == 1) throw StateError('cms down');
          return Future.value([const SitemapUrl(loc: 'https://x/th')]);
        });
        final down = await handler(get('http://x/sitemap.xml'));
        expect(down.statusCode, 503);
        final up = await handler(get('http://x/sitemap.xml'));
        expect(up.statusCode, 200);
        expect(loads, 2);
      });

      test('P1 concurrent misses share one failed load', () async {
        var loads = 0;
        final gate = Completer<void>();
        final handler = wrap(() async {
          loads++;
          await gate.future;
          throw StateError('cms down');
        });
        final pending = [
          for (var i = 0; i < 2; i++)
            Future.sync(() => handler(get('http://x/sitemap.xml'))),
        ];
        await Future<void>.delayed(Duration.zero);
        gate.complete();
        final responses = await Future.wait(pending);
        expect(responses.map((response) => response.statusCode), [503, 503]);
        expect(loads, 1);
      });

      test('P1 cache expires after cacheFor', () async {
        var loads = 0;
        var clock = DateTime.utc(2026, 12);
        final handler = wrap(
          () async {
            loads++;
            return [SitemapUrl(loc: 'https://x/v$loads')];
          },
          cacheFor: const Duration(minutes: 1),
          now: () => clock,
        );
        final first = await handler(get('http://x/sitemap.xml'));
        expect(await first.readAsString(), contains('https://x/v1'));

        clock = clock.add(const Duration(seconds: 59));
        final cached = await handler(get('http://x/sitemap.xml'));
        expect(await cached.readAsString(), contains('https://x/v1'));
        expect(loads, 1);

        clock = clock.add(const Duration(seconds: 1));
        final refreshed = await handler(get('http://x/sitemap.xml'));
        expect(await refreshed.readAsString(), contains('https://x/v2'));
        expect(loads, 2);
      });

      test('P1 cacheFor defaults to ten minutes', () async {
        var loads = 0;
        var clock = DateTime.utc(2026, 12);
        final handler = sitemapMiddleware(() async {
          loads++;
          return <SitemapUrl>[];
        }, now: () => clock)((_) => Response.notFound('inner'));
        await handler(get('http://x/sitemap.xml'));
        clock = clock.add(const Duration(minutes: 9, seconds: 59));
        await handler(get('http://x/sitemap.xml'));
        expect(loads, 1);
        clock = clock.add(const Duration(seconds: 1));
        await handler(get('http://x/sitemap.xml'));
        expect(loads, 2);
      });
    });

    test('does not serve a versioned URL as the sitemap', () async {
      final handler = const Pipeline()
          .addMiddleware(assetMiddleware(buildId: 'b1'))
          .addMiddleware(sitemapMiddleware(() async => []))
          .addHandler((_) => Response.notFound('inner'));
      final versioned = await handler(get('http://x/_v/b1/sitemap.xml'));
      expect(versioned.statusCode, isNot(200));
      expect(versioned.headers['cache-control'], 'no-store');
      final plain = await handler(get('http://x/sitemap.xml'));
      expect(plain.statusCode, 200);
      expect(
        plain.headers['cache-control'],
        'public, max-age=0, s-maxage=86400',
      );
    });
  });
}

class _CountingUrls extends IterableBase<SitemapUrl> {
  _CountingUrls(this._urls);

  final List<SitemapUrl> _urls;
  int iterations = 0;

  @override
  Iterator<SitemapUrl> get iterator {
    iterations++;
    return _urls.iterator;
  }
}

class _CaptureStdout implements Stdout {
  final _buffer = StringBuffer();
  String get text => _buffer.toString();

  @override
  void writeln([Object? object = '']) => _buffer.writeln(object);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
