# Sitemap

`package: jaspr_falserver`. Server-only: import it only from the server entrypoint and code that only the server entrypoint reaches.

## `SitemapUrl` and `renderSitemap`

| Member | Behavior |
|---|---|
| `SitemapUrl({required String loc, Map<String, String> alternates = const {}, DateTime? lastModified})` | one `<url>`: `loc`, hreflang alternates keyed by language code, and an optional last-modified time |
| `String renderSitemap(Iterable<SitemapUrl> urls)` | a `<urlset>` document with the `xhtml` namespace; escapes `&`, `<`, `>`, `"`, and `'` in every URL and language code |

`lastModified` is converted to UTC and written as a date only (`<lastmod>2026-11-23</lastmod>`). Each `alternates` entry becomes `<xhtml:link rel="alternate" hreflang="<language>" href="<url>"/>`, in map order.

```dart
final homeEntries = [
  SitemapUrl(
    loc: 'https://example.com/th',
    alternates: const {
      'th': 'https://example.com/th',
      'en': 'https://example.com/en',
    },
    lastModified: DateTime.utc(2026, 11, 23),
  ),
];

String homeSitemapXml() => renderSitemap(homeEntries);
```

## `sitemapMiddleware`

`Middleware sitemapMiddleware(Future<Iterable<SitemapUrl>> Function() load, {String path = '/sitemap.xml', Duration cacheFor = const Duration(minutes: 10)})`

- Answers `GET` and `HEAD` on `path` (a leading `/` is optional) with `renderSitemap(await load())` and `content-type: application/xml; charset=utf-8`.
- Keeps the rendered body for `cacheFor`, so `load` runs at most once per `cacheFor`, and requests that arrive while it runs share that one call. `HEAD` answers with the cached `content-length` and no body, without calling `load` or rendering while the cache is fresh.
- Every other request passes through, as does a request that `assetMiddleware` rewrote from a `_v/` URL.
- When `load` throws, answers 503 with `retry-after: 60` and writes one line to stderr. A failed load is not cached: the next request calls `load` again.
- Sets no `cache-control`; `assetMiddleware` above it does (`public, max-age=0, s-maxage=<htmlEdgeTtl>` for the sitemap).

```dart
Middleware sitemap() => sitemapMiddleware(
  () async => homeEntries,
  path: '/sitemap.xml',
);
```

## Gotchas

- A change in the CMS shows up in the sitemap up to `cacheFor` later (10 minutes by default). Lower `cacheFor` for fresher output, or pass `Duration.zero` to render again for every request that does not overlap a running load. The cache lives in one middleware instance: each server process, and each `sitemapMiddleware` call, keeps its own.
- The first request after the cache expires still renders the whole sitemap on the server isolate, which blocks other requests for as long as the render takes (about 0.2 to 0.8 s for 50,000 URLs with 2 alternates each). Requests inside `cacheFor` do not.
- `path` is compared with the request's handler-relative `url.path`, so it must match exactly; a query string is ignored by that comparison, but a trailing `/` is not.
- Register it after `assetMiddleware`; above it, the sitemap response gets no `Cache-Control`.
