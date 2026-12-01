import 'package:jaspr/jaspr.dart';
import 'package:jaspr_falkit/jaspr_falkit.dart';
import 'package:jaspr_test/server_test.dart';

void main() {
  testServer('AppleMeta loads no splash script by default', (tester) async {
    tester.pumpComponent(
      const Document.head(children: [AppleMeta(iconUrl: 'https://x/i.png')]),
    );
    final response = await tester.request('/');

    expect(response.body, isNot(contains('iosPWASplash')));
    expect(response.body, isNot(contains('unpkg.com')));
  });

  testServer('SeoMetaTags loads no third-party script by default', (
    tester,
  ) async {
    tester.pumpComponent(
      const Document.head(children: [SeoMetaTags(title: 'T')]),
    );
    final response = await tester.request('/');

    expect(response.body, isNot(contains('unpkg.com')));
  });

  testServer('SeoMetaTags passes apple.pwaScript to AppleMeta', (tester) async {
    tester.pumpComponent(
      const Document.head(
        children: [
          SeoMetaTags(
            title: 'T',
            apple: AppleMeta(pwaScript: 'https://cdn/s.js'),
          ),
        ],
      ),
    );
    final response = await tester.request('/');

    expect(response.body, contains('iosPWASplash('));
  });

  testServer('SeoDefaults.apple.pwaScript reaches SeoMetaTags', (tester) async {
    tester.pumpComponent(
      const SeoDefaults(
        apple: AppleMeta(pwaScript: 'https://cdn/s.js'),
        child: Document.head(children: [SeoMetaTags(title: 'T')]),
      ),
    );
    final response = await tester.request('/');

    expect(response.body, contains('iosPWASplash('));
  });

  testServer('AppleMeta renders no script for a blank pwaScript', (
    tester,
  ) async {
    tester.pumpComponent(
      const Document.head(
        children: [AppleMeta(pwaScript: '  ', iconUrl: 'https://x/i.png')],
      ),
    );
    final response = await tester.request('/');

    expect(response.body, isNot(contains('iosPWASplash')));
  });

  testServer('F3 SeoMetaTags passes appleIcon from the page and SeoDefaults', (
    tester,
  ) async {
    tester.pumpComponent(
      const SeoDefaults(
        apple: AppleMeta(appleIcon: '/default-apple-180.png'),
        child: Document.head(
          children: [
            SeoMetaTags(
              title: 'T',
              apple: AppleMeta(appleIcon: '/page-apple-180.png'),
            ),
          ],
        ),
      ),
    );
    final body = (await tester.request('/')).body;

    expect(body, contains('rel="apple-touch-icon"'));
    expect(body, contains('/page-apple-180.png'));
    expect(body, isNot(contains('/default-apple-180.png')));
  });

  testServer('F3 SeoMetaTags falls back to the SeoDefaults appleIcon', (
    tester,
  ) async {
    tester.pumpComponent(
      const SeoDefaults(
        apple: AppleMeta(appleIcon: '/default-apple-180.png'),
        child: Document.head(children: [SeoMetaTags(title: 'T')]),
      ),
    );
    final body = (await tester.request('/')).body;

    expect(body, contains('/default-apple-180.png'));
  });

  testServer('a page iconUrl beats the SeoDefaults appleIcon', (tester) async {
    tester.pumpComponent(
      const SeoDefaults(
        apple: AppleMeta(appleIcon: '/site.png'),
        child: Document.head(
          children: [
            SeoMetaTags(
              title: 'T',
              apple: AppleMeta(iconUrl: '/page.png'),
            ),
          ],
        ),
      ),
    );
    final body = (await tester.request('/')).body;

    final link = RegExp('<link[^>]*rel="apple-touch-icon"[^>]*>')
        .firstMatch(body)
        ?.group(0);
    expect(link, contains('href="/page.png"'));
    expect(body, isNot(contains('/site.png')));
  });

  testServer('a page iconUrl without apple beats the SeoDefaults appleIcon', (
    tester,
  ) async {
    tester.pumpComponent(
      const SeoDefaults(
        apple: AppleMeta(appleIcon: '/site.png'),
        iconUrl: '/site-default.png',
        child: Document.head(
          children: [SeoMetaTags(title: 'T', iconUrl: '/page.png')],
        ),
      ),
    );
    final body = (await tester.request('/')).body;

    final link = RegExp('<link[^>]*rel="apple-touch-icon"[^>]*>')
        .firstMatch(body)
        ?.group(0);
    expect(link, contains('href="/page.png"'));
  });

  testServer('a SeoDefaults appleIcon beats the SeoDefaults iconUrl', (
    tester,
  ) async {
    tester.pumpComponent(
      const SeoDefaults(
        apple: AppleMeta(appleIcon: '/site.png'),
        iconUrl: '/site-default.png',
        child: Document.head(children: [SeoMetaTags(title: 'T')]),
      ),
    );
    final body = (await tester.request('/')).body;

    final link = RegExp('<link[^>]*rel="apple-touch-icon"[^>]*>')
        .firstMatch(body)
        ?.group(0);
    expect(link, contains('href="/site.png"'));
  });

  testServer('a page without an icon falls back to the SeoDefaults icon', (
    tester,
  ) async {
    tester.pumpComponent(
      const SeoDefaults(
        apple: AppleMeta(appleIcon: '/site.png'),
        child: Document.head(
          children: [
            SeoMetaTags(
              title: 'T',
              apple: AppleMeta(iconUrl: ' '),
            ),
          ],
        ),
      ),
    );
    final body = (await tester.request('/')).body;

    final link = RegExp('<link[^>]*rel="apple-touch-icon"[^>]*>')
        .firstMatch(body)
        ?.group(0);
    expect(link, contains('href="/site.png"'));
  });

  testServer('F4 a blank appleIcon falls back to iconUrl', (tester) async {
    tester.pumpComponent(
      const Document.head(
        children: [
          AppleMeta(
            appleIcon: '',
            iconUrl: '/icon-180.png',
            pwaScript: 'https://cdn/s.js',
          ),
        ],
      ),
    );
    final body = (await tester.request('/')).body;

    final link = RegExp('<link[^>]*rel="apple-touch-icon"[^>]*>')
        .firstMatch(body)
        ?.group(0);
    expect(link, contains('href="/icon-180.png"'));
    expect(body, contains('iosPWASplash("/icon-180.png"'));
  });

  testServer('F4 a blank appleIcon and iconUrl write no apple-touch-icon', (
    tester,
  ) async {
    tester.pumpComponent(
      const Document.head(
        children: [AppleMeta(appleIcon: ' ', iconUrl: '')],
      ),
    );
    final body = (await tester.request('/')).body;

    expect(body, isNot(contains('apple-touch-icon')));
  });

  const breakout = "x'</script><script>alert(1)//";
  const cases = <String, AppleMeta>{
    'pwaScript': AppleMeta(pwaScript: breakout, iconUrl: 'i', color: '#000'),
    'iconUrl': AppleMeta(pwaScript: 'https://cdn/s.js', iconUrl: breakout),
    'color': AppleMeta(
      pwaScript: 'https://cdn/s.js',
      iconUrl: 'i',
      color: breakout,
    ),
  };
  for (final MapEntry(key: field, value: meta) in cases.entries) {
    testServer('AppleMeta escapes $field in its inline script', (tester) async {
      tester.pumpComponent(Document.head(children: [meta]));
      final response = await tester.request('/');

      expect(response.body, contains('iosPWASplash('));
      expect(response.body, contains(r'\u003c/script\u003e'));
      expect(response.body, isNot(contains('</script><script>alert(1)')));
    });
  }
}
