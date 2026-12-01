import 'package:jaspr/jaspr.dart';
import 'package:jaspr_falkit/jaspr_falkit.dart';
import 'package:jaspr_test/server_test.dart';

/// Returns the `content` of the first `<meta>` whose [attr] equals [key].
String? _metaContent(String body, String attr, String key) {
  final tag = RegExp('<meta[^>]*$attr="${RegExp.escape(key)}"[^>]*>')
      .firstMatch(body)
      ?.group(0);
  if (tag == null) return null;
  return RegExp('content="([^"]*)"').firstMatch(tag)?.group(1);
}

/// Returns the `id` of every `<meta>` in [body], in document order.
List<String> _metaIds(String body) => [
  for (final tag in RegExp('<meta[^>]*>').allMatches(body))
    ?RegExp('id="([^"]*)"').firstMatch(tag.group(0)!)?.group(1),
];

void main() {
  testServer('SeoMetaTags renders no msvalidate.01 by default', (tester) async {
    tester.pumpComponent(
      const Document.head(children: [SeoMetaTags(title: 'T')]),
    );
    final response = await tester.request('/');

    expect(response.body, isNot(contains('msvalidate.01')));
  });

  testServer('SeoMetaTags renders the given msValidate', (tester) async {
    tester.pumpComponent(
      const Document.head(
        children: [
          SeoMetaTags(
            title: 'T',
            microsoft: MicrosoftMeta(msValidate: 'abc'),
          ),
        ],
      ),
    );
    final response = await tester.request('/');

    expect(response.body, contains('msvalidate.01'));
    expect(response.body, contains('content="abc"'));
  });

  testServer('SeoMetaTags keeps schemaWebSite fields beside the fallback', (
    tester,
  ) async {
    tester.pumpComponent(
      SeoDefaults(
        siteName: 'Site',
        child: Document.head(
          children: [
            SeoMetaTags(
              title: 'T',
              schemaWebSite: WebSiteSchemaData(
                potentialAction: WebSiteSchema.createSearchAction(
                  searchUrlTemplate: 'https://x.com/s?q={q}',
                ),
                sameAs: const ['https://x.com/a'],
              ),
            ),
          ],
        ),
      ),
    );
    final response = await tester.request('/');

    expect(response.body, contains('"potentialAction"'));
    expect(response.body, contains('"sameAs":["https://x.com/a"]'));
    expect(response.body, contains('"name":"Site"'));
  });

  testServer('SeoMetaTags lets schemaWebSite.name win over the fallbacks', (
    tester,
  ) async {
    tester.pumpComponent(
      Document.head(
        children: [
          SeoMetaTags(
            title: 'T',
            schemaWebSite: WebSiteSchemaData(name: 'X'),
          ),
        ],
      ),
    );
    final response = await tester.request('/');

    expect(response.body, contains('"name":"X"'));
    expect(response.body, isNot(contains('"name":"T"')));
  });

  testServer('MicrosoftMeta renders no msvalidate.01 for a blank value', (
    tester,
  ) async {
    tester.pumpComponent(
      const Document.head(children: [MicrosoftMeta(msValidate: '  ')]),
    );
    final response = await tester.request('/');

    expect(response.body, isNot(contains('msvalidate.01')));
  });

  testServer('DefaultMeta canonical in an inner head replaces the outer one', (
    tester,
  ) async {
    tester.pumpComponent(
      const Document.head(
        children: [
          DefaultMeta(canonical: 'https://a/'),
          Document.head(children: [DefaultMeta(canonical: 'https://b/')]),
        ],
      ),
    );
    final response = await tester.request('/');

    expect('rel="canonical"'.allMatches(response.body), hasLength(1));
    expect(response.body, contains('href="https://b/"'));
    expect(response.body, isNot(contains('href="https://a/"')));
  });

  testServer('SeoMetaTags keeps schemaBlogPosting fields beside the fallback', (
    tester,
  ) async {
    tester.pumpComponent(
      Document.head(
        children: [
          SeoMetaTags(
            title: 'Post',
            type: OgType.article,
            schemaBlogPosting: BlogPostingSchema(
              about: const {'@type': 'Thing', 'name': 'Dart'},
            ),
          ),
        ],
      ),
    );
    final response = await tester.request('/');

    expect(response.body, contains('"about"'));
    expect(response.body, contains('"headline":"Post"'));
  });

  testServer('LinkHeader keeps links that differ only in href', (tester) async {
    tester.pumpComponent(
      const Document.head(
        children: [
          LinkHeader(rel: 'preload', href: '/a.woff2'),
          LinkHeader(rel: 'preload', href: '/b.woff2'),
        ],
      ),
    );
    final response = await tester.request('/');

    expect(response.body, contains('/a.woff2'));
    expect(response.body, contains('/b.woff2'));
  });

  testServer('DefaultMeta favicon in an inner head replaces the outer one', (
    tester,
  ) async {
    tester.pumpComponent(
      const Document.head(
        children: [
          DefaultMeta(favicon: '/a.ico', faviconSvg: '/a.svg'),
          Document.head(
            children: [DefaultMeta(favicon: '/b.ico', faviconSvg: '/b.svg')],
          ),
        ],
      ),
    );
    final response = await tester.request('/');

    expect('rel="icon"'.allMatches(response.body), hasLength(2));
    expect(response.body, contains('href="/b.ico"'));
    expect(response.body, contains('href="/b.svg"'));
    expect(response.body, isNot(contains('/a.ico')));
    expect(response.body, isNot(contains('/a.svg')));
  });

  testServer('F2 a page twitter keeps the SeoDefaults card', (tester) async {
    tester.pumpComponent(
      const SeoDefaults(
        twitter: TwitterMeta(card: 'summary', site: '@acme'),
        child: Document.head(
          children: [
            SeoMetaTags(
              title: 'T',
              twitter: TwitterMeta(creator: '@ada'),
            ),
          ],
        ),
      ),
    );
    final body = (await tester.request('/')).body;

    expect(_metaContent(body, 'name', 'twitter:creator'), '@ada');
    expect(_metaContent(body, 'name', 'twitter:image'), isNull);
    expect(_metaContent(body, 'name', 'twitter:card'), 'summary');
  });

  testServer('F2 twitter:card is summary without an image', (tester) async {
    tester.pumpComponent(
      const SeoDefaults(
        twitter: TwitterMeta(site: '@acme'),
        child: Document.head(children: [SeoMetaTags(title: 'T')]),
      ),
    );
    final body = (await tester.request('/')).body;

    expect(_metaContent(body, 'name', 'twitter:card'), 'summary');
  });

  testServer('F2 twitter:card is summary_large_image with an image', (
    tester,
  ) async {
    tester.pumpComponent(
      const Document.head(
        children: [
          SeoMetaTags(title: 'T', imageUrl: 'https://acme.example/og.png'),
        ],
      ),
    );
    final body = (await tester.request('/')).body;

    expect(_metaContent(body, 'name', 'twitter:card'), 'summary_large_image');
  });

  for (final locale in ['th_TH', 'th-TH']) {
    testServer('F8 locale $locale: og:locale underscore, inLanguage hyphen', (
      tester,
    ) async {
      tester.pumpComponent(
        SeoDefaults(
          locale: locale,
          child: const Document.head(children: [SeoMetaTags(title: 'T')]),
        ),
      );
      final body = (await tester.request('/')).body;

      expect(_metaContent(body, 'property', 'og:locale'), 'th_TH');
      expect(body, contains('"inLanguage":"th-TH"'));
    });
  }

  testServer('P3 meta ids are stable without hashing', (tester) async {
    tester.pumpComponent(
      const SeoDefaults(
        author: 'Ada',
        imageUrl: 'https://acme.example/og.png',
        locale: 'en_US',
        twitter: TwitterMeta(site: '@acme'),
        child: Document.head(
          children: [
            SeoMetaTags(
              title: 'T',
              description: 'D',
              type: OgType.article,
              url: 'https://acme.example/p',
            ),
          ],
        ),
      ),
    );
    final first = _metaIds((await tester.request('/')).body);
    final second = _metaIds((await tester.request('/')).body);

    expect(first, isNotEmpty);
    expect(second, first);
    expect(
      first,
      containsAll(['meta-property-og:title', 'meta-name-twitter:card']),
    );
    expect(first, everyElement(startsWith('meta-')));
  });

  testServer('P3 Meta id adds the given id', (tester) async {
    tester.pumpComponent(
      const Document.head(
        children: [Meta(id: 'x', name: 'robots', content: 'a', unique: true)],
      ),
    );
    final ids = _metaIds((await tester.request('/')).body);

    expect(ids, ['meta-name-robots-x']);
  });

  testServer('P3 a name and a property with the same text both render', (
    tester,
  ) async {
    tester.pumpComponent(
      const Document.head(
        children: [
          Meta(name: 'x', content: 'by name', unique: true),
          Meta(property: 'x', content: 'by property', unique: true),
        ],
      ),
    );
    final body = (await tester.request('/')).body;

    expect(_metaContent(body, 'name', 'x'), 'by name');
    expect(_metaContent(body, 'property', 'x'), 'by property');
    expect(_metaIds(body), containsAll(['meta-name-x', 'meta-property-x']));
  });
}
