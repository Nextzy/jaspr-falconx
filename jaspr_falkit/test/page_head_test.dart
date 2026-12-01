import 'package:jaspr/jaspr.dart';
import 'package:jaspr_falkit/jaspr_falkit.dart';
import 'package:jaspr_test/server_test.dart';

PageHead _head(
  String path,
  void Function(PageSeoContext) capture, {
  String languageCode = 'en',
  String? defaultLanguageCode,
}) => PageHead(
  languageCode: languageCode,
  supportedLanguageCodes: const ['th', 'en'],
  siteUrl: 'https://nonthawit.com',
  path: path,
  defaultLanguageCode: defaultLanguageCode,
  rootBreadcrumbName: 'Nonthawit',
  breadcrumbName: (segment) => segment == 'projects' ? 'Projects' : null,
  seo: (ctx) {
    capture(ctx);
    return const SeoMetaTags(title: 'T');
  },
);

void main() {
  testServer('PageHead builds url, alternates, and breadcrumbs', (
    tester,
  ) async {
    late PageSeoContext ctx;
    tester.pumpComponent(_head('/en/projects/42', (c) => ctx = c));
    final response = await tester.request('/');

    expect(ctx.url, 'https://nonthawit.com/en/projects/42');
    expect(ctx.canonical, ctx.url);
    expect(ctx.alternateLanguageUrls.map((t) => '${t.locale}=${t.url}'), [
      'th=https://nonthawit.com/th/projects/42',
      'en=https://nonthawit.com/en/projects/42',
      'x-default=https://nonthawit.com/th/projects/42',
    ]);
    expect(ctx.breadcrumbItems.map((b) => b.url), [
      'https://nonthawit.com/en',
      'https://nonthawit.com/en/projects',
      'https://nonthawit.com/en/projects/42',
    ]);
    expect(ctx.breadcrumbItems.map((b) => b.name), [
      'Nonthawit',
      'Projects',
      '42',
    ]);
    expect(response.body, contains('lang="en"'));
  });

  testServer('PageHead emits no breadcrumbs for an empty path', (tester) async {
    late PageSeoContext ctx;
    tester.pumpComponent(_head('', (c) => ctx = c));
    await tester.request('/');
    expect(ctx.breadcrumbItems, isEmpty);
  });

  testServer('PageHead handles a Thai path', (tester) async {
    late PageSeoContext ctx;
    tester.pumpComponent(
      _head('/th/tools', (c) => ctx = c, languageCode: 'th'),
    );
    final response = await tester.request('/');

    expect(ctx.url, 'https://nonthawit.com/th/tools');
    expect(ctx.alternateLanguageUrls.map((t) => '${t.locale}=${t.url}'), [
      'th=https://nonthawit.com/th/tools',
      'en=https://nonthawit.com/en/tools',
      'x-default=https://nonthawit.com/th/tools',
    ]);
    expect(ctx.breadcrumbItems.map((b) => b.url), [
      'https://nonthawit.com/th',
      'https://nonthawit.com/th/tools',
    ]);
    expect(response.body, contains('lang="th"'));
  });

  testServer('PageHead keeps a path without a locale segment', (tester) async {
    late PageSeoContext ctx;
    tester.pumpComponent(_head('/policies/abc', (c) => ctx = c));
    await tester.request('/');

    expect(ctx.alternateLanguageUrls.map((t) => '${t.locale}=${t.url}'), [
      'th=https://nonthawit.com/policies/abc',
      'en=https://nonthawit.com/policies/abc',
      'x-default=https://nonthawit.com/policies/abc',
    ]);
    // Mirrors page_state.dart:154-215: no segment is skipped, URLs get the
    // page language prefix.
    expect(ctx.breadcrumbItems.map((b) => b.url), [
      'https://nonthawit.com/en',
      'https://nonthawit.com/en/policies',
      'https://nonthawit.com/en/policies/abc',
    ]);
    expect(ctx.breadcrumbItems.map((b) => b.name), [
      'Nonthawit',
      'policies',
      'abc',
    ]);
  });

  testServer('PageHead drops the query and fragment from every URL', (
    tester,
  ) async {
    late PageSeoContext ctx;
    tester.pumpComponent(_head('/th/blogs/a?fbclid=x#top', (c) => ctx = c));
    await tester.request('/');

    expect(ctx.url, 'https://nonthawit.com/th/blogs/a');
    expect(ctx.canonical, 'https://nonthawit.com/th/blogs/a');
    expect(ctx.alternateLanguageUrls.map((t) => '${t.locale}=${t.url}'), [
      'th=https://nonthawit.com/th/blogs/a',
      'en=https://nonthawit.com/en/blogs/a',
      'x-default=https://nonthawit.com/th/blogs/a',
    ]);
    expect(ctx.breadcrumbItems.last.url, 'https://nonthawit.com/en/blogs/a');
  });

  testServer('PageHead points x-default at defaultLanguageCode', (
    tester,
  ) async {
    late PageSeoContext ctx;
    tester.pumpComponent(
      _head('/en/projects/42', (c) => ctx = c, defaultLanguageCode: 'th'),
    );
    await tester.request('/');

    final alternates = {
      for (final t in ctx.alternateLanguageUrls) t.locale: t.url,
    };
    expect(alternates['x-default'], 'https://nonthawit.com/th/projects/42');
    expect(alternates['en'], 'https://nonthawit.com/en/projects/42');
    expect(ctx.canonical, 'https://nonthawit.com/en/projects/42');
  });

  testServer('an inner head replaces the outer hreflang links', (tester) async {
    Component page(String path) => PageHead(
      languageCode: 'en',
      supportedLanguageCodes: const ['th', 'en'],
      siteUrl: 'https://nonthawit.com',
      path: path,
      rootBreadcrumbName: 'Nonthawit',
      seo: (ctx) => SeoMetaTags(
        title: 'T',
        alternateLanguageUrls: ctx.alternateLanguageUrls,
      ),
    );
    tester.pumpComponent(
      Document.head(children: [page('/en/'), page('/en/posts/1')]),
    );
    final response = await tester.request('/');

    for (final locale in ['en', 'x-default']) {
      expect(
        'hreflang="$locale"'.allMatches(response.body).length,
        1,
        reason: locale,
      );
    }
    expect(response.body, contains('href="https://nonthawit.com/en/posts/1"'));
    expect(response.body, isNot(contains('href="https://nonthawit.com/en"')));
  });

  testServer('F5 breadcrumb URLs keep percent-escapes and the trailing slash', (
    tester,
  ) async {
    late PageSeoContext ctx;
    tester.pumpComponent(_head('/en/a%20b/caf%C3%A9/', (c) => ctx = c));
    await tester.request('/');

    expect(ctx.canonical, 'https://nonthawit.com/en/a%20b/caf%C3%A9/');
    expect(ctx.breadcrumbItems.map((b) => b.url), [
      'https://nonthawit.com/en',
      'https://nonthawit.com/en/a%20b',
      'https://nonthawit.com/en/a%20b/caf%C3%A9/',
    ]);
    expect(ctx.breadcrumbItems.last.url, ctx.canonical);
    expect(ctx.breadcrumbItems.map((b) => b.name), [
      'Nonthawit',
      'a b',
      'café',
    ]);
  });

  testServer('F5 breadcrumbName receives the decoded segment', (tester) async {
    final seen = <String>[];
    tester.pumpComponent(
      PageHead(
        languageCode: 'th',
        supportedLanguageCodes: const ['th', 'en'],
        siteUrl: 'https://nonthawit.com',
        path: '/th/${Uri.encodeComponent('ไทย')}',
        rootBreadcrumbName: 'Nonthawit',
        breadcrumbName: (segment) {
          seen.add(segment);
          return null;
        },
        seo: (_) => const SeoMetaTags(title: 'T'),
      ),
    );
    await tester.request('/');

    expect(seen, ['ไทย']);
  });

  testServer('F6 a two-letter first segment that is no locale stays a page', (
    tester,
  ) async {
    late PageSeoContext ctx;
    tester.pumpComponent(_head('/ai/tools', (c) => ctx = c));
    await tester.request('/');

    expect(ctx.url, 'https://nonthawit.com/ai/tools');
    expect(ctx.alternateLanguageUrls.map((t) => '${t.locale}=${t.url}'), [
      'th=https://nonthawit.com/ai/tools',
      'en=https://nonthawit.com/ai/tools',
      'x-default=https://nonthawit.com/ai/tools',
    ]);
    expect(ctx.breadcrumbItems.map((b) => b.url), [
      'https://nonthawit.com/en',
      'https://nonthawit.com/en/ai',
      'https://nonthawit.com/en/ai/tools',
    ]);
  });

  testServer('F7 x-default is the same URL on every page of a cluster', (
    tester,
  ) async {
    late PageSeoContext en;
    late PageSeoContext th;
    tester.pumpComponent(
      Component.fragment([
        _head('/en/p', (c) => en = c),
        _head('/th/p', (c) => th = c, languageCode: 'th'),
      ]),
    );
    await tester.request('/');

    String xDefault(PageSeoContext c) =>
        c.alternateLanguageUrls.firstWhere((t) => t.locale == 'x-default').url!;
    expect(xDefault(en), 'https://nonthawit.com/th/p');
    expect(xDefault(th), xDefault(en));
  });

  testServer('PageHead renders a path with a malformed percent-escape', (
    tester,
  ) async {
    late PageSeoContext ctx;
    tester.pumpComponent(_head('/en/%E0%B8', (c) => ctx = c));
    final response = await tester.request('/');

    expect(response.statusCode, 200);
    expect(ctx.alternateLanguageUrls.map((t) => '${t.locale}=${t.url}'), [
      'th=https://nonthawit.com/th/%E0%B8',
      'en=https://nonthawit.com/en/%E0%B8',
      'x-default=https://nonthawit.com/th/%E0%B8',
    ]);
    expect(ctx.breadcrumbItems.map((b) => b.url), [
      'https://nonthawit.com/en',
      'https://nonthawit.com/en/%E0%B8',
    ]);
    expect(ctx.breadcrumbItems.map((b) => b.name), ['Nonthawit', '%E0%B8']);
  });

  testServer('PageHead keeps a malformed first segment as a page', (
    tester,
  ) async {
    late PageSeoContext ctx;
    tester.pumpComponent(_head('/%E0%B8/tools', (c) => ctx = c));
    await tester.request('/');

    expect(ctx.breadcrumbItems.map((b) => b.url), [
      'https://nonthawit.com/en',
      'https://nonthawit.com/en/%E0%B8',
      'https://nonthawit.com/en/%E0%B8/tools',
    ]);
    expect(ctx.alternateLanguageUrls.map((t) => t.url).toSet(), {
      'https://nonthawit.com/%E0%B8/tools',
    });
  });
}
