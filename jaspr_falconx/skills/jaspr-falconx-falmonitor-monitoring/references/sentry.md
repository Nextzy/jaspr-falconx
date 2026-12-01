# Sentry

`package: jaspr_falmonitor`. `SentryHandler.instance` wraps the `sentry` package, which this barrel does not re-export.

## `SentryAnalyticOption`

| Field | Default | Meaning |
|---|---|---|
| `dns` | required | the Sentry DSN (the field name is a typo for DSN) |
| `sendDefaultPii` | `false` | copied to Sentry's `sendDefaultPii`; on web it only adds the auto-inferred IP address (`{{auto}}`) |
| `beforeSend` | `null` | runs after the built-in scrub on each event; return `null` to drop it |
| `enabled` | `true` | `false` keeps the handler off |

`initial(option)` stores the option and, when enabled, runs `Sentry.init` with `dsn`, `sendDefaultPii`, and a `beforeSend` that scrubs URLs, then calls your `beforeSend`. Errors from `Sentry.init` are not caught.

## URL scrub

Every event passes through the scrub before your `beforeSend` sees it. It cuts each URL at its first `?` or `#`:

- structured fields: the request `url` is cut and its `queryString` and `fragment` cleared; breadcrumb data `url`, `from`, and `to` are cut, and `http.query` and `http.fragment` removed; the feedback `url` is cut;
- free text: every `http`, `https`, `ws`, or `wss` URL, in any letter case, inside exception values (a `DioException` message carries the full request URL), the message and its params, breadcrumb messages and data, `transaction`, tag values, fingerprint entries, `extra`, the feedback message, and every context except Sentry's typed ones (device, os, app, browser, culture, gpu, response, trace, runtimes, flags). An object there that JSON cannot hold, such as a `Uri` or an exception, becomes its `toString()` first, the text Sentry would send.

In free text a URL ends only at whitespace or at `"`, `<`, or `>`, which an encoded URL (a `Uri`, or `location.href`) never holds raw. A string built by pasting an unencoded value into a query can hold them, so its match ends early and the rest of the query leaks; build logged URLs with `Uri.https(host, path, queryParameters)` so the values are encoded. Everything from its `?` or `#` up to there is removed, punctuation right after the URL included: `(see https://a.io/x?t=1)` becomes `(see https://a.io/x`, while `{"u":"https://a.io/x?t=1","code":42}` keeps `"code":42`.

A URL without a scheme in free text is not caught. The user agent, timezone, and device context stay. Feedback events from `Sentry.captureFeedback` also reach your `beforeSend`, after the scrub; so would transactions, which this package does not enable.

```dart
const String sentryDsn = 'https://publicKey@o0.ingest.sentry.io/0';

final sentryOption = SentryAnalyticOption(
  dns: sentryDsn,
  beforeSend: (event, hint) =>
      event.message?.formatted.contains('ResizeObserver') ?? false
      ? null
      : event,
);
```

The callback's parameter types are inferred; add `sentry` to your `pubspec.yaml` and import `package:sentry/sentry.dart` only to name `SentryEvent` or `Hint` yourself.

## What each call sends

| Call | Sent to Sentry |
|---|---|
| `captureError(error, stackTrace:, attributes:)` | `Sentry.captureException(error, stackTrace:)`; with `attributes`, a message whose text is `attributes.toString()` |
| `captureEvent(type:, name:, screenName:, eventAttributes:)` | an info-level `SentryEvent`, described below |
| `setupUserIdentifier(userId:, attributes:)` | the scope's user, described below |
| `captureScreenView` | nothing |

`captureEvent` builds:

- message `User action: <type>` plus ` on <name>` when `name` is set, where `<type>` is `type` split on `_` with each word capitalized (`add_to_cart` becomes `Add To Cart`);
- `transaction` set to `screenName`, or `unknown_screen`;
- tags `action.type`, `action.target` (from `name`), `screen`, and `event.category: user_interaction`;
- a `user_action` context and one breadcrumb carrying `eventAttributes`; the breadcrumb category is `ui.<kind>`, where `<kind>` comes from the first of these checks that `type` contains, in order: `click` or `tap` (click), `add`, `remove` or `delete` (remove), `swipe` or `scroll` (navigation), `search`, `filter`, `share`, `submit`; otherwise `action`;
- fingerprint `['user_action', type, screenName ?? 'unknown_screen']`, so Sentry groups events by action type and screen.

`setupUserIdentifier` sets a `SentryUser` with `id: userId`. It reads `email`, `username`, `name`, and `ipAddress` from `attributes` (each must be a `String`) and puts every other key in the user's `data`. The `segment`, `userType`, and `plan` keys also become the tags `user.segment`, `user.type`, and `user.plan`.

```dart
Future<void> identifySignedInUser(String userId, String email) =>
    SentryHandler.instance.setupUserIdentifier(
      userId: userId,
      attributes: {'email': email, 'plan': 'pro'},
    );
```

## Gotchas

- `Monitoring.init` already called `setupUserIdentifier` with the device id and `deviceInfo` (`platform`, `browser_name`, `language`, `screen_width`, `screen_height`). A later call replaces that user, so the device data is gone unless you pass it again (`Monitoring.deviceInfo`).
- `setupUserIdentifier`, `captureError`, and `captureEvent` catch their own errors and log them with `Log.w` from `jaspr_faltool`; a failed report never throws.
- `sendDefaultPii` defaults to `false`; set it to `true` only when users consented to IP collection. It does not limit the rest: the Sentry web SDK always attaches the User-Agent header, the page URL (the scrub cuts its query and fragment), the timezone name, `deviceMemory`, available screen size, `devicePixelRatio`, orientation, and online state. Drop anything else in your `beforeSend`.
- The device id sent as the Sentry user id lives in memory per page until the app calls `Monitoring.grantStorageConsent()`; after that it persists in `localStorage`, so consent guidance applies to Sentry too, not only Umami.
