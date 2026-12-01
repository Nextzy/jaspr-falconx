# Changelog

## 5.0.0

`jaspr_falconnect`, `jaspr_falmodel`, `jaspr_faltool`, and so `jaspr_falconx` move from `dart-falconx` 2.5.1 to 3.0.0.

### Breaking

- `dart-falconx` 3.0.0 changes what these packages re-export: the HTTP cache, `AuthConfig.allowedHosts`, the nullable `isUseToken`, the `Result` and stream helpers, the JSON-RPC `id` and `data` types, the `SocketClient` rewrite and `RequestSocketService` API, the removed `retryWithBackoff`, `guard`, `Future.delayed`, and `combineLatest`, and the date, number, and string extensions. Read its [3.0.0 changelog](https://github.com/Nextzy/dart-falconx/blob/3.0.0/CHANGELOG.md) before you upgrade; every item under its `Breaking` heading reaches an app through these barrels.
- `FalRepository.runDataCatching`, `FalUsecase.runDomainCatching`, and `ServerData` take the `type` of a thrown object that is not a `CommonException` or a `DioException` from `toException(stackTrace:)` instead of `SystemErrorType.unexpected`. Each keeps its class (`DataLayerException`, `DomainLayerException`, and `CommonException`), the thrown object as `originalException`, and the stack trace, and leaves `userMessage` `null` so your `mapUserMessage` still translates it. A branch on `SystemErrorType.unexpected` now sees the types below:

  | Thrown | `type` before | `type` now |
  |---|---|---|
  | `FormatException` | `SystemErrorType.unexpected` | `InputErrorType.invalidFormat` |
  | `TypeError` or `NoSuchMethodError` | `SystemErrorType.unexpected` | `InputErrorType.type` |
  | `RangeError` | `SystemErrorType.unexpected` | `InputErrorType.outOfRange` |
  | `ArgumentError` | `SystemErrorType.unexpected` | `InputErrorType.argument` |
  | `StateError` | `SystemErrorType.unexpected` | `SystemErrorType.system` |
  | `TimeoutException` | `SystemErrorType.unexpected` | `TimeoutErrorType.timeout` |
  | a plain `Exception` or a generic `IOException` | `SystemErrorType.unexpected` | `SystemErrorType.unknown` |
  | a `dart:io` socket, TLS, HTTP, or file error | `SystemErrorType.unexpected` | the matching `ConnectivityErrorType` or `StorageErrorType` |
  | `ConcurrentModificationError` | `SystemErrorType.unexpected` | `SystemErrorType.concurrency` |
  | `OutOfMemoryError` or `StackOverflowError` | `SystemErrorType.unexpected` | `SystemErrorType.system` |
  | `AsyncError` | `SystemErrorType.unexpected` | `AsyncErrorType.stream` |
  | any other `Error`, such as `UnsupportedError` | `SystemErrorType.unexpected` | `SystemErrorType.unexpected` |
  | any other object | `SystemErrorType.unexpected` | `SystemErrorType.unknown` |

- A `DioException` that `FalRepository.runDataCatching` and `FalUsecase.runDomainCatching` catch now carries the stack trace of the catch, not the one Dio recorded.
- `FalUsecase.runDomainCatching` now sets `developerMessage` to the text of the thrown object on the `DomainLayerException`; before it was `null`.
- `ServerData` turns a thrown object into a `CommonException` that carries `developerMessage` and `originalException`; before, a thrown non-`Exception` object kept only its text and an `Exception` had no `developerMessage`. A thrown `DioException` becomes the `NetworkException` that `toException()` builds from it, so `statusCode` survives and `userMessage` holds the default message of that status.
- `CacheHeaderPolicy.headerFor` takes a new required `hasCredentials` parameter. Pass `true` when the request carried `authorization` or one of `sessionCookieNames`; only the HTML row reads it. `assetMiddleware` already passes it.
- `assetMiddleware` answers 404 with `no-store` for every `_v/<id>/` path whose extension is not `js`, `mjs`, `css`, `map`, `wasm`, an image extension, or a font extension. Before, only a path with no extension got the 404, so a `.json` or `.txt` file under `_v/` is no longer served; link it from an unversioned path.
- A page request that carries an `authorization` header, or a cookie named in the new `CacheHeaderPolicy.sessionCookieNames`, gets `private, no-store` instead of `public, max-age=0, s-maxage=<htmlEdgeTtl>`, and a `_v/` request whose response says `text/html` gets `no-store`. List your session cookie in `sessionCookieNames`, which is empty by default; see Security.
- `validInternalCmsUrl`, and so the URL `resolveServerCmsBaseUrl` returns and passes to its probe, is now the form `Uri` prints: lowercase scheme and host, upper-case percent escapes (`%2f` becomes `%2F`), decoded unreserved escapes (`%7e` becomes `~`), and no default port (`:80` on `http`, `:443` on `https`). A URL that was already in that form comes back unchanged.
- `Monitoring.init` no longer reads or writes `localStorage`. It uses a random device id held in memory for the page, so each page load reports a new id until the app calls the new `Monitoring.grantStorageConsent()`, which adopts the stored `monitoring_device_id` or stores the current id. Call it on every page load once your consent tool says yes; `Monitoring.revokeStorageConsent()` deletes the stored id and switches to a new one. A 4.x id already in `localStorage` is not removed before consent, since that would need storage access; a grant adopts it and a revoke deletes it.
- `Monitoring.getDeviceId()` is removed; read `Monitoring.userDeviceId`, which no longer throws before `init`.
- Sentry events lose the query and fragment of every URL before they are sent, which often hold tokens, emails, or reset links. A default `beforeSend` cuts them from the request URL, breadcrumb `url`, `from`, and `to`, the feedback URL, the page URL Sentry attaches, the request URL inside a `DioException` message, and every `http`, `https`, `ws`, or `wss` URL in exception values, messages, breadcrumb messages and data, `transaction`, tags, fingerprint, `extra`, and `contexts`, then runs the new `SentryAnalyticOption.beforeSend`. An app that reads them in Sentry must carry the data elsewhere. A URL without a scheme in free text is not scrubbed. An object in `extra`, message params, breadcrumb data, or your own `contexts` reaches Sentry as its scrubbed `toString()`, the text Sentry already sent for it.
- `browser_name` reports Chromium Edge (`Edg/`, `EdgA/`, `EdgiOS/`) as Edge, and Chrome (`CriOS/`) and Firefox (`FxiOS/`) on iOS as Chrome and Firefox; before, they came back as Chrome and Safari. A dashboard that segments by `browser_name` shows a shift from Chrome and Safari to Edge, Chrome, and Firefox.
- `ResultStreamFetcher.fetch` cancels the subscription of an earlier `fetch` on the same fetcher, so the latest fetch wins. Before, the first `call` kept running after `close()`, and its end closed the fetcher before the second `call` could report. Code that relied on two `call` streams feeding one fetcher must merge them into one `call`.
- `ResultStreamFetcher.isClose` is `true` from the moment `close()` starts, not once the controller is closed, and `fetch` on a fetcher whose `close()` has started throws `StateError('ResultStreamFetcher is closed')`. Code that polls `isClose` to wait for the close to finish must await `close()` instead.
- `KeyValueStorage.save` returns `false` when the browser's storage quota is full; before, `setItem` threw the `QuotaExceededError` and a caller could catch it. Check the return value instead.
- `DefaultOpenGraphMeta.imageWidth` and `imageHeight` are `String?` with no constructor default; the `1200` and `630` fallback moved into `build`. Before, any `openGraph:` passed to `SeoMetaTags` reset `og:image:width` and `og:image:height` to 1200 by 630 over the page and `SeoDefaults` sizes; now they keep those sizes. A `DefaultOpenGraphMeta` used alone still writes 1200 by 630.
- `TwitterMeta.card` is `String?` with no default. `twitter:card` is the given card, else `summary_large_image` when `image` is set, else `summary`. Before, the default `summary_large_image` hid the `SeoDefaults.twitter` card whenever a page passed its own `twitter:`, and imageless pages claimed a large image; a card-less `TwitterMeta` also no longer writes an empty `twitter:card`.
- `PageHead` takes the first path segment as a language code only when it is in `supportedLanguageCodes`. A path such as `/ai/tools` keeps its alternates and breadcrumbs as they are; before, the two-letter `ai` was swapped for each language and dropped from the breadcrumbs.
- `PageHead` writes `x-default` as `defaultLanguageCode ?? supportedLanguageCodes.first`. Before, a null `defaultLanguageCode` pointed `x-default` at each page itself, so the pages of one `hreflang` cluster disagreed. Pass `defaultLanguageCode` to choose another language.
- `PageHead` breadcrumb URLs keep the percent-escapes of `path` and a trailing slash on the last crumb, so when the path starts with `languageCode` the last crumb equals `PageSeoContext.url`. A path without a language segment still gets the `languageCode` prefix in its crumbs, as before. Before, they were decoded (`/en/a b`) and lost the slash. `breadcrumbName` still receives the decoded segment.
- `SeoMetaTags` writes `og:locale` with an underscore (`th_TH`) and schema `inLanguage` with a hyphen (`th-TH`), whichever spelling `locale` holds.
- `BlogPostingSchema.datePublished` and `dateModified`, `BlogSchema.dateCreated` and `dateModified`, `ArticleOpenGraphMeta.publishedTime` and `modifiedTime`, and any `DateTime` that `encodeScriptJson` writes are converted with `toUtc()`. A local time now ends in `Z`; before, it had no offset and a crawler read it in its own timezone. A `DateTime.utc` value is unchanged.
- `BlogSchema` writes a plain-string `publisher` as `{"@type": publisherType ?? "Organization", "name": ..., "logo": ImageObject}` and a plain-string `author` as `{"@type": authorType ?? "Person", "name": ...}`. Before, it wrote the bare string and dropped `publisherType`, `publisherLogo`, and `authorType`. A map or schema value is written as given.
- `ArticleSchema.scholarlyArticle` takes `isPartOf` as `Map<String, dynamic>?`; before, it was `dynamic` and any other value was dropped without an error. A URL string no longer compiles.
- `ContactPointSchema.emergency` no longer writes `contactOption: TollFree` or `hoursAvailable: 24/7`. It takes an optional `contactOption` and `hoursAvailable`, both `SchemaDataType<Schema>?` like `customerService`; pass `ContactPointSchema.create24x7Hours().toSchemaDataType()` for round-the-clock hours.
- `Meta(unique: true)` writes the id `meta-name-<name>` and `-property-<property>` for each one set, then `-<id>` when `id` is set, instead of a 5-character SHA-256 hash. The id is the same on every render, and the hash no longer runs for each of the 30 or so tags of a page. A selector that matched the old hashed id must use the new one.
- `sitemapMiddleware` keeps the rendered sitemap for the new `cacheFor`, 10 minutes by default; before, every GET and HEAD called `load` and rendered the whole body, which stalled the server isolate for 0.2 to 0.8 s on a 50,000-URL sitemap. A page you publish can take up to `cacheFor` to show in `/sitemap.xml`, and a `load` you already cache yourself now stacks its lifetime on top. Pass `cacheFor: Duration.zero` to render again for every request that does not overlap a running load. Requests that arrive during a load share it, a failed load is not cached, and `HEAD` answers with the cached `content-length`.
- `FalUsecase.requiredResultData` rethrows a `NetworkException` as a `NetworkException`, so `statusCode`, `response`, and `requestOptions` survive; before, it came back as a plain `CommonException` that kept only the type. A failed request now reaches an `on NetworkException` branch around a use case, which it skipped before, and an `is NetworkException` check on a caught `CommonException` is now true. An `on CommonException` branch still catches it, since `NetworkException` extends `CommonException`; a branch that tests `NetworkException` after `CommonException` in one `catch` chain never runs, so put it first.
- `pickLocale` reads a q-value by the RFC 9110 grammar: `0` to `1` with at most three decimals. Before, `NaN`, `Infinity`, `5`, and other numbers that `double.tryParse` accepts ranked above a plain tag, so `th;q=NaN` beat `en`; now each ranks as 0 and the language is refused. A client that sent such a value and got that language now gets the next one.

### Security

- `assetMiddleware` no longer serves a page under `_v/<buildId>/` marked `immutable`. A path such as `_v/<id>/en/account/settings.html` or `_v/<id>/feed.xml`, which Jaspr renders as a page, reached the inner handler and got `public, max-age=31536000, immutable`, so a CDN could cache one visitor's page for a year. Now only an asset extension, listed under Breaking, is forwarded.
- A page request with an `authorization` header, or a cookie named in the new `CacheHeaderPolicy.sessionCookieNames`, now gets `private, no-store` instead of `public, max-age=0, s-maxage=<htmlEdgeTtl>`. Versioned assets, images, and fonts keep their policy, and a `cache-control` your handler set still wins. `sessionCookieNames` is empty by default: list your session cookie, or its per-visitor pages stay edge-cacheable.
- `resolveServerCmsBaseUrl` no longer writes the `user:password@` of the internal CMS URL to its log line, in its encoded or decoded form. Before, a probe error that named the URL put the password in the log.
- `assetMiddleware` answers `no-store` to a `_v/` request whose response says `text/html`, so a dynamic route that answers an asset-looking path cannot be cached as `immutable`.
- Sentry events no longer carry URL query strings or fragments, and `jaspr_falmonitor` stores no identifier in `localStorage` before the app grants storage consent; both are listed under Breaking.

### Changed

- `jaspr_falserver` exports `versionedContextKey`, the key `assetMiddleware` sets in the context of a request it rewrote from `_v/`. A dynamic handler can check it and refuse the request.
- The `jaspr_falconnect` skill notes that an app which adds `auth` with `copyWith` must also set `baseUrl` or `auth.allowedHosts`.

### Fixed

- `SeoMetaTags` resolves the `apple-touch-icon` per level: the page's `apple` icon (`appleIcon`, else `iconUrl`), then the page's own `iconUrl`, then the `SeoDefaults.apple` icon the same way. Before, a site default `appleIcon` beat the page's own `iconUrl`.
- `SeoMetaTags` passes `AppleMeta.appleIcon`, from the page and from `SeoDefaults.apple`, on to the `apple-touch-icon` link; before, it dropped the value and the link never appeared.
- `PageHead` renders a path with a malformed percent-escape, such as `/en/%E0%B8`. Before, decoding a segment threw a `FormatException` and one bad URL failed the server render; now that segment stays as written in the alternates and breadcrumbs.
- `AppleMeta` with a blank `appleIcon` falls back to `iconUrl` for the `apple-touch-icon` link and the splash script; before, it wrote a link with an empty `href`, which iOS resolves to the page itself.
- `Monitoring.init` starts Sentry and Umami in a browser that blocks site data. Before, the `localStorage` read threw before any handler started, so error tracking stayed off for that user; now storage errors are logged and the in-memory device id is kept.
- `KeyValueStorage` no longer throws in a browser that blocks site data: `load` returns `null`, `loadSafe` returns `defaultData`, `save` returns `false`, and `delete` and `deleteAll` do nothing. Each failure is logged with `Log.w`. Before, a `@client` island that read a preference in `initState` failed to build. `save` returning `false` for a full quota is listed under Breaking.
- `ResultStreamFetcherList.fetchStream` and `fetchFuture` start a new fetch for a key right after `closeSync`, `closeAsync`, or a fetcher that closed itself on done or failure. Before, a fetcher read as open until its async close finished, so the call returned the closing stream and never listened to the new `call`.
- `EmojiWrapper.wrapEmojis` keeps a flag such as 🇹🇭 and a multi-person or multi-part ZWJ sequence such as 👨‍👩‍👧 in one tag. Before, it wrapped each regional indicator, and each part after the first ZWJ, separately.
- `ResultStreamFetcher.close()` completes on a fetcher whose `stream` nobody listened to. Before, `await fetcher.close()` waited for a first listener and never returned.
- `requestHeader`, `setResponseStatus`, `setResponseHeader`, `markNotCacheable`, and `applyPageErrorStatus` act as in the browser outside a server render. Before, they threw a `TypeError` naming `ServerAppBinding` under `jaspr_test`'s `testComponents`; now `requestHeader` returns `null` and the others do nothing.
- `localeFromPath` and `switchLocalePath` find the query or fragment with two string scans instead of a regular expression, so the cost no longer grows with the length of a path that has no query.

## 4.6.1

### Fixed

- An app can list any set of `jaspr_fal*` packages at one release tag, such as `jaspr_falconnect` with `jaspr_falmodel`. Each package now depends on its siblings as git dependencies at the release tag instead of `path: ../`. Tags up to 4.6.0 still need the tag's full commit hash as `ref:` when one listed package depends on another.

### Changed

- `jaspr_falmonitor` moves from 0.2.0 to 4.6.1 and now carries the repository version like every other package.
- An app that builds against a local clone through `dependency_overrides` must override every `jaspr_fal*` package it reaches; a sibling left out stays on its git `ref:`.

## 4.6.0

Library defects that the package skills had documented as gotchas are fixed, and several defaults change, so read Changed before you upgrade. `jaspr_falmonitor` moves from 0.1.0 to 0.2.0.

### Added

- `jaspr_falconnect`: the barrel re-exports `jaspr_falmodel`, so an app that imports `jaspr_falconnect` no longer needs a second import for the models. It also ships the `jaspr_falmodel` skill copies.
- A new `melos run check:constructors` guards against constructors written without the type name (`new(...)` and `factory name(...)`), which consuming apps on jaspr_builder 0.23.5 cannot build.

### Changed

- `jaspr_falmonitor`: `sendDefaultPii` now defaults to `false`. Set it to `true` to get the old behaviour.
- `jaspr_falmonitor`: `Monitoring` sends five attributes instead of the browser fingerprint, plus a random device id. Ids stored by an earlier version are replaced.
- `jaspr_falmonitor`: when you set `scriptUrl` and `websiteId`, `UmamiHandler` adds the tracker script, so remove a tracker you added by hand or the page loads it twice. Without them it adds nothing.
- `jaspr_falkit`: `AppleMeta` loads no iOS splash script unless you set `pwaScript`.
- `jaspr_falkit`: `MicrosoftMeta` writes `msvalidate.01` only when you set `msValidate`; it no longer writes a placeholder.
- `jaspr_falkit`: the page title is escaped, so pass plain text and not HTML entities such as `&amp;`.
- `jaspr_falconx`: `pageErrorStatus` answers 404 when `requiredResultData` finds null or invalid data, with or without a `type`, and when a typed failure wraps a CMS 404. Before, all three answered 503.

### Fixed

- `jaspr_falkit`: script-embedded JSON, such as JSON-LD, is escaped so a value cannot close the `<script>` tag.
- `jaspr_falkit`: `SeoMetaTags` merges the `schemaWebSite` and `schemaBlogPosting` you pass over its defaults and keeps every field of both.
- `jaspr_falkit`: `LinkHeader` ids include `href`, so two links with the same `rel` no longer replace each other. The canonical, manifest, `image_src`, apple-touch-icon, the two favicon links, and the hreflang alternates use fixed ids, so a deeper head still replaces them.
- `jaspr_falkit`: schemas encode `DateTime` as ISO-8601, and they encode lazy iterables, `toJson` results, and `const` maps.
- `jaspr_falkit`: `SchemaGroup` no longer mutates the schemas it groups.
- `jaspr_falconx`: `ServerData` no longer fails the request when `load` throws. A thrown `CommonException` reaches `errorBuilder` unchanged, and any other error is wrapped as `SystemErrorType.unexpected`.
- `jaspr_falconnect`: a second debounced fetch caller receives the latest state.
- `jaspr_falmonitor`: `UmamiHandler.initial` loads the tracker once per page and stops waiting for it after 10 seconds. Calls made while the tracker is missing are skipped.
- `jaspr_falmonitor`: `autoTrack: false` maps to `data-auto-track="false"`, which turns off all automatic Umami tracking.
- `jaspr_falmonitor`: the skill now lists what Sentry's web SDK sends whatever `sendDefaultPii` says (user agent, page URL, timezone, and device hints). This package scrubs none of it; add your own Sentry scrubbing if you need less.
- `jaspr_faltool`: `ShareUtils` does nothing on the server, and `copyToClipboard` returns the real result of the write.
- `jaspr_falmodel`: `mapData` and `mapState` keep the event of the state they transform.

## 4.5.0

`jaspr_falmonitor` now ships a skill, so it moves from 0.0.1 to 0.1.0.

### Added

- Each `jaspr_fal*` package ships skills under its own `skills/` directory, and an app installs them with `dart run skills@ get`. The CLI reads only the packages an app lists directly, so `jaspr_falconx` and the packages that re-export another package also carry generated copies of the skills for what they re-export. `README.md` lists which skills each package gives you.

### Changed

- `jaspr_faltool`, `jaspr_falmodel`, and `jaspr_falconnect` depend on `dart_faltool`, `dart_falmodel`, and `dart_falconnect` 2.5.0.

## 4.4.1

`jaspr_falmonitor` is unchanged and keeps its own version.

### Fixed

- `jaspr_falconx`: `logServerInfo` writes its `[INFO]` line to standard output instead of standard error. Log hosts such as Railway tag every standard-error line as an error, so an expected failure that `ServerData.quietWhen` logs, such as a missing post answered with 404, showed up next to real errors. `logServerError` still writes to standard error.

## 4.4.0

A Jaspr server can now send the baseline security headers from one middleware. `jaspr_falmonitor` is unchanged and keeps its own version.

### Added

- `jaspr_falserver`: `securityHeadersMiddleware` adds `referrer-policy`, `permissions-policy`, and `content-security-policy` to every response and keeps a header the inner handler already set. The defaults are `defaultReferrerPolicy`, `defaultPermissionsPolicy`, and a script-free `defaultContentSecurityPolicy`; pass `null` for a parameter to turn that header off. A value with `\r` or `\n` throws `ArgumentError`.

## 4.3.0

A page can now answer 404 or 503 from the CMS status, a locale switcher can build its links, and a server can reach the CMS over a private URL and publish a sitemap. `jaspr_falmonitor` is unchanged and keeps its own version.

### Added

- `jaspr_falconx`: `pageErrorStatus(error)` returns 404 when the CMS answered 403 or 404, and 503 for every other failure, so crawlers retry. `isExpectedPageFailure(error)` is true for a missing record, which suits `ServerData.quietWhen`. `switchLocalePath(path, toCode, supported)` replaces the locale segment of a path, or prefixes one when the path has none, and keeps the query and fragment.
- `jaspr_falserver`: `validInternalCmsUrl` normalizes a private CMS URL and returns null when it is empty or not an absolute `http`/`https` URL. `resolveServerCmsBaseUrl` picks that URL only when a probe reaches it, and otherwise falls back to the public URL. It falls back silently when the internal URL is unset or blank, and logs one line when the URL is set but malformed or the probe fails or throws. `pingOk` is a probe for it: it asks `/server/ping` and returns true on a 200, and it throws on another status, a network error, or a 2-second timeout. `SitemapUrl`, `renderSitemap`, and `sitemapMiddleware` write a sitemap with hreflang alternates and serve it on GET and HEAD; a failing loader gives 503 with `retry-after: 60`.
- `jaspr_falkit`: `PageHead` takes an optional `defaultLanguageCode`. When set, the `x-default` alternate points at that language's URL; when null, it points at the current page as before.
- `jaspr_falkit`: `ThemeBootScript` takes an optional `preferenceAttribute`. When set, the script writes the preference (`light`, `dark`, `system`) to that `<html>` attribute and writes the resolved theme (`light` or `dark`, following `prefers-color-scheme` live) to `data-theme`, which is what daisyUI reads. `window.falSetTheme` updates both. The default output is unchanged.
- `jaspr_faltool`: `ShareLinks` builds share URLs without touching the browser: `facebook(url)`, `x(url, {text})`, `linkedIn(url, {summary})`, and `line(url, {text})`. `ShareUtils.shareTo*` now opens these URLs, so its output is unchanged.
- `jaspr_falconx`: `applyPageErrorStatus(context, error)` sets the response status from `pageErrorStatus(error)` and, for a 503, `retry-after: 60`. It does nothing in the browser.
- `jaspr_falconnect`: `FalRepository` is the data-layer sibling of `FalUsecase`. Its `runDataCatching` returns the call's `Result` and turns a thrown error into a failed `Result`: a `DioException` becomes the `NetworkException` from `toException()`, a `CommonException` becomes a `DataLayerException` with the same type, and any other object becomes an unexpected `DataLayerException`.

### Changed

- `jaspr_falserver`: `assetMiddleware` keeps versioned URLs away from the sitemap route.

### Fixed

- `jaspr_falkit`: `DefaultOpenGraphMeta` no longer preloads the share image, so the page stops downloading it early on every load.
- `jaspr_falkit`: `PageHead` builds the canonical, `og:url`, alternates, and `PageSeoContext.url` from the path alone, so a query string such as `?fbclid=abc` or a fragment no longer reaches them.

## 4.2.0

`NavigationProgress` is now flat by default, with no shadow. The new `glow` parameter restores the 4.1.0 look.

## 4.1.0

A site that does full page loads on navigation can now show a thin progress bar, and `ServerData` can log an expected failure without a stack trace. `jaspr_falmonitor` is unchanged and keeps its own version.

### Added

- `jaspr_falkit`: `NavigationProgress`. It draws a bar fixed to the top of the page when the next page takes longer than `showDelay` (150 ms by default) to arrive after a link click. You can set `color`, `height`, and `zIndex`. The bar does not creep for visitors who prefer reduced motion. It is a plain inline script, so it works before any island loads.
- `jaspr_falconx`: `ServerData.quietWhen`. When it returns true for a failed load, `ServerData` logs one info line with the exception type and message and no stack trace. The response stays the same: `no-store` and `errorBuilder`. The line goes through the new `logServerInfo`, which writes to stderr on the server, in release builds too.

## 4.0.0

falconx moves from SPA-style hydration to Jaspr islands. Pages render on the server, and only `@client` islands hydrate. `jaspr_falmonitor` is unchanged and keeps its own version.

### Added

- `jaspr_falserver` (new package): `CacheHeaderPolicy`, `assetMiddleware`, `versionedPath`, `splitVersion`, `versionedServerOptions`. `CacheHeaderPolicy` takes `htmlEdgeTtl`, `imageTtl`, and `fontTtl`, and gives a public policy only to a `GET` or `HEAD` response that sets no cookie. It is not called `CachePolicy` because `dio_cache_interceptor` exports a `CachePolicy` through `jaspr_falconnect`, and the two names would clash in a server entrypoint that imports both barrels.
- `jaspr_falconx`: `ServerData`, `requestHeader`, `setResponseStatus`, `setResponseHeader`, `markNotCacheable`, `logServerError`, `pickLocale`, `localeFromPath`, and `FalUsecase` with its `mapUserMessage` hook. `markNotCacheable(context)` sets `cache-control: no-store` on the page being rendered; call it when the page renders with partial data. `setResponseHeader(context, name, value)` sets any response header, such as `Retry-After`. Both do nothing in the browser. `logServerError` writes to stderr on the server, in release builds too, and `ServerData` uses it to log a failed load.
- `jaspr_falkit`: `ThemeBootScript`, `themeStorageKey`, `nextThemeMode`, `setThemePreference` (requires `ThemeBootScript` in the document head), `PageHead`, `PageSeoContext`, `SpeculationRules`, `speculationRulesJson`.
- `jaspr_faltool`: formatter extensions. The string member is `truncateText` because `dart_faltool` already defines `String.truncate`. Apps that move their own `truncate` extension onto falconx must rename those calls.
- `jaspr_falconnect`: `jasprHttpClientConfig`, and a dependency on `pretty_dio_logger`. Its `debugLogging` parameter defaults to `kDebugMode`, so release builds do not add the logger interceptor.

### Removed (breaking)

- `PreloadFamily`, `PreloadListFamily`, `PreloadComponentNotifier`, `ComponentStateNotifier`, `NullableComponentStateNotifier`.
- The json and riverpod codecs.
- `ThemeManager` and `ThemeProvider`.
- The `jaspr_riverpod` dependency and its re-export. Apps that still use Riverpod must depend on `jaspr_riverpod` directly. The `jaspr_falconx` barrel no longer hides `AsyncError`, so `AsyncError` from `dart:async` is visible again through it.

### Migration: SPA hydration to islands

- `PreloadFamily` and `syncWith`: use `ServerData` on server-only pages. Riverpod 3's default provider retry kept a failed server-side `FutureProvider.future` from ever settling, so requests hung (seen on an unknown policy id). `ServerData` has no retry, and a failed `Result` renders the error builder with `cache-control: no-store`.
- `ThemeManager`: put `ThemeBootScript` in the document head and call `setThemePreference` from a `@client` island.
- Page SEO base: use `PageHead`.
- App cache middleware: use `jaspr_falserver.assetMiddleware` with `versionedServerOptions`, which gives client assets fingerprinted URLs.
- Client entry: use `runApp(const ClientApp())` from Jaspr, so only `@client` islands hydrate.

#### Wiring

`jaspr_falserver/README.md` has the full server recipe: `Jaspr.initializeApp(options: versionedServerOptions(defaultServerOptions, buildId))`, `gzipMiddleware` added before `assetMiddleware`, `BUILD_ID` passed with `jaspr build --dart-define-server=BUILD_ID=<id>`, `versionedPath` for links in the head, the header table, and the Cloudflare Cache Rule that HTML needs before the edge caches it.

Name the header policy `CacheHeaderPolicy`; the 4.0.0 drafts called it `CachePolicy`. A page that renders with partial data calls `markNotCacheable(context)`, and a page that answers 503 can add `Retry-After` with `setResponseHeader(context, 'retry-after', '60')`.
