# Assets and cache headers

`package: jaspr_falserver`. Server-only: import it only from the server entrypoint and code that only the server entrypoint reaches.

## `assetMiddleware`

`Middleware assetMiddleware({required String? buildId, CacheHeaderPolicy policy = const CacheHeaderPolicy()})`

For each request:

1. A path `_v/<id>/<rest>` whose extension is not an asset extension gets a 404 with `cache-control: no-store`; the inner handler is never called. The asset extensions are `js`, `mjs`, `css`, `map`, `wasm`, the image extensions, and the font extensions of the table below. A page route (`_v/<id>/en/profile`) and a page suffix Jaspr renders (`_v/<id>/en/about.html`, `_v/<id>/feed.xml`) both fall here, so no page is served under a versioned URL and marked `immutable`.
2. Any other `_v/<id>/<rest>` is forwarded as `/<rest>`, whatever `<id>` is, so a tab left open across a deploy still gets the current file. The forwarded request carries `versionedContextKey` in its context; a dynamic handler that must not answer a versioned URL (an API route) checks `request.context.containsKey(versionedContextKey)` and answers 404.
3. The response gets the `cache-control` value `policy` chooses, unless the inner handler already set one. The request has credentials when it carries an `authorization` header or a cookie whose name is in `policy.sessionCookieNames`.

## Header policy

`CacheHeaderPolicy.headerFor` returns the first row that matches, top to bottom, for the original request path (version prefix included).

| Response | `Cache-Control` |
|---|---|
| Inner handler already set `cache-control` | kept |
| Method other than `GET` or `HEAD` | `no-store` |
| Response with a `set-cookie` header | `no-store` |
| Status other than 2xx or 304 | `no-store` |
| `_v/<current build id>/<file>` | `public, max-age=31536000, immutable` |
| `_v/<other id>/<file>`, or any `_v/` path when `buildId` is null or empty | `no-store` |
| Image (`avif`, `webp`, `svg`, `png`, `jpg`, `jpeg`, `gif`, `ico`) | `public, max-age=<imageTtl>` (default 1 day) |
| Font (`woff2`, `woff`, `ttf`, `otf`) | `public, max-age=<fontTtl>` (default 30 days) |
| Anything else, HTML included, for a request with credentials | `private, no-store` |
| Anything else, HTML included | `public, max-age=0, s-maxage=<htmlEdgeTtl>` (default 1 day) |

Browsers always revalidate HTML (`max-age=0`), while the CDN keeps it for `s-maxage`. A 304 gets the same header as the 2xx it revalidates. Credentials change only the last two rows: versioned assets, images, and fonts keep their policy.

`CacheHeaderPolicy.headerFor` takes `required bool hasCredentials` beside the other request facts; `assetMiddleware` computes it, so call `headerFor` yourself only in a custom middleware.

```dart
// Middleware is from package:shelf.
Middleware assetsWithShortHtmlCache(String? buildId) => assetMiddleware(
  buildId: buildId,
  policy: const CacheHeaderPolicy(
    htmlEdgeTtl: Duration(hours: 1),
    imageTtl: Duration(days: 7),
    fontTtl: Duration(days: 365),
    sessionCookieNames: {'sid'},
  ),
);
```

## Versioned paths

| Member | Behavior |
|---|---|
| `kVersionPrefix` | `'_v'` |
| `versionedPath(path, buildId)` | `_v/<buildId>/<path>` with one leading `/` dropped; with a null or empty `buildId`, `path` without that leading `/` |
| `splitVersion(path)` | `(id:, rest:)` for `_v/<id>/<rest>` (a leading `/` allowed), else `null` |
| `versionedServerOptions(base, buildId)` | a copy of `base` with `clientId` and `stylesId` passed through `versionedPath` |

```dart
String stylesheetHref(String? buildId) => versionedPath('styles.css', buildId);

bool isVersionedRequest(String path) => splitVersion(path) != null;
```

`versionedServerOptions` moves only the script and stylesheet that Jaspr injects. Version every other file you link from the head with `versionedPath`. Its result is relative (`_v/<id>/styles.css`), so it resolves from the site root only under `<base href="/">`, which Jaspr's `Document` emits by default; if your app changes `base`, prefix the result with `/`.

## Pages that must not be cached

A page whose server render used partial data (one of several CMS calls failed) must say so, or the CDN keeps the incomplete page for `htmlEdgeTtl`. Call `markNotCacheable` from `jaspr_falconx` in that component; `assetMiddleware` then keeps its `no-store`.

A page that differs per visitor needs no call when the request carries `Authorization`, or a cookie you list in `sessionCookieNames`: the response is `private, no-store`.

## CDN notes

- Cloudflare does not cache HTML by default, so the HTML row has no effect at the edge until a Cache Rule makes HTML eligible for cache and respects the origin `Cache-Control`.
- Do not add `stale-while-revalidate` to the HTML header; Cloudflare documents that `s-maxage` disables it.
- Purge the edge on every deploy and whenever content changes. Until a purge runs, the edge serves the old HTML for up to `htmlEdgeTtl`.

## Gotchas

- `sessionCookieNames` is empty by default. An app with a session cookie must list its name, or its per-visitor pages stay edge-cacheable (`s-maxage`) and a CDN can serve one visitor's page to another. A cookie that is not a session (a consent or locale cookie) stays out of the set, or every page turns private.
- The allowlist and the 404 rest on Jaspr rendering a page only for a last segment with no dot or one of `allowedPathSuffixes` (default `html`, `htm`, `xml`). Two conditions bring the year-long `immutable` page back: an app that widens `allowedPathSuffixes` to an asset extension, and a dynamic route that answers 200 to an asset-looking path (`/api/me.js`). As a backstop, a response to a `_v/` request whose `content-type` is `text/html` gets `no-store`; it does not cover a non-HTML page body.
- A `_v/` URL with any extension outside the allowlist, such as `.json` or `.txt`, is a 404; serve those files from an unversioned path.
- The 404 for a versioned page route is answered inside `assetMiddleware`, so a middleware added after it never sees that response; add `securityHeadersMiddleware` before it.
- `buildId` null in local runs is expected: links stay unversioned and nothing gets `immutable`.
- `versionedServerOptions` copies the jaspr 0.23 `ServerOptions` fields one by one; a field a newer jaspr adds is dropped until this package copies it.
