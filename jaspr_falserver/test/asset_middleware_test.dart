import 'package:jaspr_falserver/jaspr_falserver.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  late String seen;
  late Request seenRequest;
  Response inner(Request r) {
    seen = r.url.path;
    seenRequest = r;
    return Response.ok('x');
  }

  final handler = assetMiddleware(buildId: 'b1')(inner);
  Future<Response> get(String path) async =>
      handler(Request('GET', Uri.parse('http://localhost/$path')));

  test('strips current version prefix and marks immutable', () async {
    final r = await get('_v/b1/main.client.dart.js');
    expect(seen, 'main.client.dart.js');
    expect(r.headers['cache-control'], 'public, max-age=31536000, immutable');
  });

  test('serves stale version from current files with no-store', () async {
    final r = await get('_v/old/main.client.dart.js_1.part.js');
    expect(seen, 'main.client.dart.js_1.part.js');
    expect(r.headers['cache-control'], 'no-store');
  });

  test('leaves an existing cache-control alone', () async {
    final h = assetMiddleware(buildId: 'b1')(
      (_) => Response.ok('x', headers: {'cache-control': 'no-store'}),
    );
    final r = await h(Request('GET', Uri.parse('http://localhost/en/profile')));
    expect(r.headers['cache-control'], 'no-store');
  });

  test('html gets the edge policy', () async {
    expect(
      (await get('en/profile')).headers['cache-control'],
      'public, max-age=0, s-maxage=86400',
    );
  });

  test('forwards query, method and headers faithfully', () async {
    await handler(
      Request(
        'GET',
        Uri.parse('http://localhost/_v/b1/main.client.dart.js?x=1'),
        headers: {'accept-encoding': 'gzip'},
      ),
    );
    expect(seenRequest.url.path, 'main.client.dart.js');
    expect(seenRequest.url.query, 'x=1');
    expect(seenRequest.method, 'GET');
    expect(seenRequest.headers['accept-encoding'], 'gzip');
  });

  test('a versioned path without a file extension is 404 no-store', () async {
    for (final path in ['_v/b1/en/profile', '_v/old/en', '_v/b1/a.b/page']) {
      seen = '';
      final r = await get(path);
      expect(r.statusCode, 404, reason: path);
      expect(r.headers['cache-control'], 'no-store', reason: path);
      expect(seen, isEmpty, reason: '$path must not reach the inner handler');
    }
  });

  test('a versioned path with a file extension is rewritten', () async {
    final r = await get('_v/b1/scripts/umami.js');
    expect(r.statusCode, 200);
    expect(seen, 'scripts/umami.js');
    expect(r.headers['cache-control'], 'public, max-age=31536000, immutable');
  });

  group('S1 versioned page suffixes', () {
    test(
      'a page suffix under _v is 404 no-store and never forwarded',
      () async {
        for (final path in [
          '_v/b1/en/account/settings.html',
          '_v/b1/feed.xml',
          '_v/b1/no-such-page.htm',
        ]) {
          seen = '';
          final r = await get(path);
          expect(r.statusCode, 404, reason: path);
          expect(r.headers['cache-control'], 'no-store', reason: path);
          expect(
            seen,
            isEmpty,
            reason: '$path must not reach the inner handler',
          );
        }
      },
    );

    test('a missing asset stays 404 no-store', () async {
      final h = assetMiddleware(buildId: 'b1')((_) => Response.notFound(''));
      final r = await h(
        Request('GET', Uri.parse('http://localhost/_v/b1/missing.js')),
      );
      expect(r.statusCode, 404);
      expect(r.headers['cache-control'], 'no-store');
    });

    test(
      'every allowlisted asset extension is forwarded and immutable',
      () async {
        for (final e in [
          'js', 'mjs', 'css', 'map', 'wasm', //
          'avif', 'webp', 'svg', 'png', 'jpg', 'jpeg', 'gif', 'ico', //
          'woff2', 'woff', 'ttf', 'otf', //
        ]) {
          seen = '';
          final r = await get('_v/b1/a/file.$e');
          expect(seen, 'a/file.$e', reason: e);
          expect(
            r.headers['cache-control'],
            'public, max-age=31536000, immutable',
            reason: e,
          );
        }
      },
    );

    test('an extension outside the allowlist is 404 no-store', () async {
      for (final path in ['_v/b1/a.json', '_v/b1/a.txt', '_v/b1/a.JSON']) {
        seen = '';
        final r = await get(path);
        expect(r.statusCode, 404, reason: path);
        expect(r.headers['cache-control'], 'no-store', reason: path);
        expect(seen, isEmpty, reason: path);
      }
    });
  });

  group('S1 odd versioned paths never serve a page as immutable', () {
    Response page(Request r) => Response.ok(
      '<html>account of ${r.headers['cookie']}</html>',
      headers: {'content-type': 'text/html; charset=utf-8'},
    );

    for (final path in [
      '_v/b1/a.js.',
      '_v/b1/a.js/',
      '_v/b1/a%2ehtml',
      '_v/b1/a.html%3B.js',
    ]) {
      test(path, () async {
        final h = assetMiddleware(buildId: 'b1')(page);
        final r = await h(
          Request(
            'GET',
            Uri.parse('http://localhost/$path'),
            headers: {'cookie': 'session=VICTIM'},
          ),
        );
        expect(r.headers['cache-control'], 'no-store');
      });
    }
  });

  group('S1 a response that is HTML', () {
    test('under an allowlisted _v path gets no-store', () async {
      final h = assetMiddleware(buildId: 'b1')(
        (_) => Response.ok(
          '<html></html>',
          headers: {'content-type': 'text/html'},
        ),
      );
      final r = await h(
        Request('GET', Uri.parse('http://localhost/_v/b1/api/me.js')),
      );
      expect(r.statusCode, 200);
      expect(r.headers['cache-control'], 'no-store');
    });

    test('keeps a cache-control the inner handler set', () async {
      final h = assetMiddleware(buildId: 'b1')(
        (_) => Response.ok(
          '<html></html>',
          headers: {'content-type': 'text/html', 'cache-control': 'private'},
        ),
      );
      final r = await h(
        Request('GET', Uri.parse('http://localhost/_v/b1/api/me.js')),
      );
      expect(r.headers['cache-control'], 'private');
    });

    test('an unversioned page keeps the page policy', () async {
      final h = assetMiddleware(buildId: 'b1')(
        (_) => Response.ok(
          '<html></html>',
          headers: {'content-type': 'text/html'},
        ),
      );
      final r = await h(Request('GET', Uri.parse('http://localhost/en/x')));
      expect(r.headers['cache-control'], 'public, max-age=0, s-maxage=86400');
    });
  });

  group('S2 credentialed page requests', () {
    Future<Response> send(
      String path,
      Map<String, String> headers, {
      CacheHeaderPolicy policy = const CacheHeaderPolicy(),
    }) async => assetMiddleware(buildId: 'b1', policy: policy)(inner)(
      Request('GET', Uri.parse('http://localhost/$path'), headers: headers),
    );

    test('authorization makes a page private', () async {
      final r = await send('en/account', {'authorization': 'Bearer t'});
      expect(r.headers['cache-control'], 'private, no-store');
    });

    test('authorization leaves a versioned asset immutable', () async {
      final r = await send('_v/b1/main.dart.js', {'authorization': 'Bearer t'});
      expect(r.headers['cache-control'], 'public, max-age=31536000, immutable');
    });

    test('a listed session cookie makes a page private', () async {
      const policy = CacheHeaderPolicy(sessionCookieNames: {'sid'});
      final r = await send('en/account', {
        'cookie': 'a=1; sid=x',
      }, policy: policy);
      expect(r.headers['cache-control'], 'private, no-store');
    });

    test(
      'a session cookie on a second Cookie line makes a page private',
      () async {
        const policy = CacheHeaderPolicy(sessionCookieNames: {'sid'});
        final r = await assetMiddleware(buildId: 'b1', policy: policy)(inner)(
          Request(
            'GET',
            Uri.parse('http://localhost/en/account'),
            headers: {
              'cookie': ['a=1', 'sid=x'],
            },
          ),
        );
        expect(r.headers['cache-control'], 'private, no-store');
      },
    );

    test('an unlisted cookie keeps the public page policy', () async {
      const policy = CacheHeaderPolicy(sessionCookieNames: {'sid'});
      final r = await send('en/account', {'cookie': 'a=1'}, policy: policy);
      expect(r.headers['cache-control'], 'public, max-age=0, s-maxage=86400');
    });

    test('a cookie named sid does nothing with the default policy', () async {
      final r = await send('en/account', {'cookie': 'sid=x'});
      expect(r.headers['cache-control'], 'public, max-age=0, s-maxage=86400');
    });
  });

  test('versionedContextKey marks a request rewritten from _v', () async {
    await get('_v/b1/main.client.dart.js');
    expect(seenRequest.context[versionedContextKey], isTrue);
  });

  test('a POST response is no-store', () async {
    final r = await handler(
      Request('POST', Uri.parse('http://localhost/en/profile')),
    );
    expect(r.headers['cache-control'], 'no-store');
  });

  test('a response that sets a cookie is no-store', () async {
    final h = assetMiddleware(buildId: 'b1')(
      (_) => Response.ok('x', headers: {'set-cookie': 'a=1'}),
    );
    final r = await h(Request('GET', Uri.parse('http://localhost/en/profile')));
    expect(r.headers['cache-control'], 'no-store');
  });

  test('passes a custom policy through', () async {
    final h = assetMiddleware(
      buildId: 'b1',
      policy: const CacheHeaderPolicy(htmlEdgeTtl: Duration(hours: 1)),
    )(inner);
    final r = await h(Request('GET', Uri.parse('http://localhost/en/profile')));
    expect(r.headers['cache-control'], 'public, max-age=0, s-maxage=3600');
  });
}
