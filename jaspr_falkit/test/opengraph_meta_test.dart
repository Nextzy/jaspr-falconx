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

void main() {
  testServer('DefaultOpenGraphMeta emits og:image without preloading it', (
    tester,
  ) async {
    tester.pumpComponent(
      const DefaultOpenGraphMeta(imageUrl: 'https://nonthawit.com/share.png'),
    );
    final response = await tester.request('/');

    expect(response.body, contains('og:image'));
    expect(response.body, contains('https://nonthawit.com/share.png'));
    expect(response.body, isNot(contains('rel="preload"')));
    expect(response.body, isNot(contains('as="image"')));
  });

  testServer('F1 openGraph keeps the page and default og:image size', (
    tester,
  ) async {
    tester.pumpComponent(
      const SeoDefaults(
        imageUrl: 'https://acme.example/og.png',
        imageWidth: '800',
        imageHeight: '400',
        child: Document.head(
          children: [
            SeoMetaTags(
              title: 'T',
              imageWidth: '800',
              imageHeight: '400',
              openGraph: DefaultOpenGraphMeta(title: 'OG title'),
            ),
          ],
        ),
      ),
    );
    final body = (await tester.request('/')).body;

    expect(_metaContent(body, 'property', 'og:title'), 'OG title');
    expect(_metaContent(body, 'property', 'og:image:width'), '800');
    expect(_metaContent(body, 'property', 'og:image:height'), '400');
  });

  testServer('F1 DefaultOpenGraphMeta alone writes 1200x630', (tester) async {
    tester.pumpComponent(
      const Document.head(
        children: [
          DefaultOpenGraphMeta(imageUrl: 'https://acme.example/a.png'),
        ],
      ),
    );
    final body = (await tester.request('/')).body;

    expect(_metaContent(body, 'property', 'og:image:width'), '1200');
    expect(_metaContent(body, 'property', 'og:image:height'), '630');
  });

  testServer('F9 ArticleOpenGraphMeta writes a local DateTime in UTC', (
    tester,
  ) async {
    final local = DateTime(2026, 11, 1, 10);
    tester.pumpComponent(
      Document.head(
        children: [
          ArticleOpenGraphMeta(publishedTime: local, modifiedTime: local),
        ],
      ),
    );
    final body = (await tester.request('/')).body;

    final utc = local.toUtc().toIso8601String();
    expect(utc, endsWith('Z'));
    expect(_metaContent(body, 'property', 'article:published_time'), utc);
    expect(_metaContent(body, 'property', 'article:modified_time'), utc);
  });
}
