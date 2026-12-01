---
name: jaspr-falconx-falmonitor-monitoring
description: Use when calling `jaspr_falmonitor` APIs such as `Monitoring.init`, `Monitoring.grantStorageConsent`, `Monitoring.captureError`, `captureEvent`, or `captureScreenView`, `SentryAnalyticOption` and `SentryHandler`, `UmamiAnalyticOption` and `UmamiHandler`, or `MonitorHandler` and `AnalyticOption`, or before wiring Sentry error tracking or Umami analytics into a Jaspr app by hand.
---

# jaspr_falmonitor monitoring

Answers "does jaspr_falmonitor already provide this?" here and routes "how do I call it?" to one file under `references/`. `package: jaspr_falmonitor`; its barrel exports `Monitoring`, `MonitorHandler`, `AnalyticOption`, and the Sentry and Umami options and handlers. It does not re-export the `sentry` package.

## Capability map

`Monitoring` is a static facade over the two built-in handlers, `SentryHandler.instance` and `UmamiHandler.instance`.

| Need | Use | Sentry | Umami | Ref |
|---|---|---|---|---|
| Start monitoring in the browser | `Monitoring.init(sentry:, umami:)` | `Sentry.init` with the DSN | adds the tracker script when `scriptUrl` and `websiteId` are set | below |
| Report an error | `Monitoring.captureError(error, stackTrace:, attributes:)` | `Sentry.captureException` | does nothing | `references/sentry.md` |
| Track a user action | `Monitoring.captureEvent(type:, name:, screenName:, eventAttributes:)` | an info-level event with a breadcrumb | `umami.track(type, data)` | `references/sentry.md`, `references/umami.md` |
| Record a page view | `Monitoring.captureScreenView(path, referrer:)` | does nothing | `umami.track()` | `references/umami.md` |
| Device id and browser data | `Monitoring.userDeviceId`, `Monitoring.deviceInfo` | | | below |
| Keep the device id across visits after consent | `Monitoring.grantStorageConsent()`, `Monitoring.revokeStorageConsent()` | re-identifies the user | re-identifies the session | below |
| Drop or edit an event before it is sent | `SentryAnalyticOption(beforeSend:)` | runs after the built-in URL scrub | | `references/sentry.md` |
| Attach a signed-in user | `SentryHandler.instance.setupUserIdentifier(userId:, attributes:)` | | | `references/sentry.md` |
| Another analytics provider | subclass `MonitorHandler<O>` with an `AnalyticOption` subclass | | | below |

A handler acts only when `enabled`: it has an option, and that option's `enabled` is `true` (the default). With no option, every `capture*` call is a no-op.

## Start in the browser

```dart
const String sentryDsn = 'https://publicKey@o0.ingest.sentry.io/0';

Future<void> startMonitoring() async {
  if (!kIsWeb) return;
  await Monitoring.init(
    sentry: const SentryAnalyticOption(dns: sentryDsn, sendDefaultPii: false),
    umami: const UmamiAnalyticOption(
      websiteId: 'your-website-id',
      scriptUrl: 'https://cloud.umami.is/script.js',
    ),
  );
}

Future<void> reportFailure(Object error, StackTrace stackTrace) =>
    Monitoring.captureError(error, stackTrace: stackTrace);
```

Call `startMonitoring` once, from the client entrypoint or from a `@client` island's `initState`. `init` then:

1. runs each given handler's `initial`;
2. collects `deviceInfo` from `navigator` and `screen`: exactly `platform`, `browser_name`, `language`, `screen_width`, and `screen_height`, or a single `error` key when the browser read fails;
3. uses a random 32-character hex device id from `Random.secure()`, held in memory for this page only; with storage consent granted, it reads `localStorage` key `monitoring_device_id` instead, adopting a valid stored id or storing the in-memory one (a stored value in any other format is replaced);
4. sends the device id and those five attributes (or the single `error` key) to both handlers' `setupUserIdentifier`.

`Monitoring.deviceInfo` throws until `init` has run. The type parameter on `init` is unused.

## Storage consent

The library's own code never reads or writes `localStorage` before consent, so without it every page load gets a new device id. A third-party tracker it loads (Umami's script) may still read `localStorage`. Once your consent tool says yes, call `Monitoring.grantStorageConsent()` on every page load, before or after `init`; before `init`, it applies when `init` runs. On grant it adopts the stored id (a 4.x id included) or stores the current one, and sends the new id to both handlers when it changed. `Monitoring.revokeStorageConsent()` deletes the stored id, switches to a new in-memory id, and re-identifies.

```dart
Future<void> onConsentChanged({required bool allowsStorage}) => allowsStorage
    ? Monitoring.grantStorageConsent()
    : Monitoring.revokeStorageConsent();
```

A browser that blocks site data makes `localStorage` throw; the library logs a warning and keeps the in-memory id, and the handlers still start.

## Your own provider

`Monitoring` calls only the two built-in handlers, so a handler of your own is called directly.

```dart
class LogAnalyticOption extends AnalyticOption {
  const LogAnalyticOption({super.enabled});
}

class LogMonitorHandler extends MonitorHandler<LogAnalyticOption> {
  @override
  Future<void> initial(LogAnalyticOption option) async => this.option = option;

  @override
  Future<void> setupUserIdentifier({
    required String userId,
    Map<String, Object>? attributes,
  }) async {}

  @override
  Future<void> captureEvent({
    required String type,
    String? name,
    String? screenName,
    Map<String, Object>? eventAttributes,
  }) async {
    if (enabled) print('event $type $name');
  }

  @override
  Future<void> captureScreenView(String path, {String? referrer}) async {}

  @override
  Future<void> captureError(
    Object error, {
    StackTrace? stackTrace,
    Map<String, Object>? attributes,
  }) async {
    if (enabled) print('error $error');
  }
}
```

The abstract methods return `FutureOr<void>`; a `Future<void>` override is valid. `initial` must set `option`, or `enabled` stays `false`.

## Do not reinvent

- Before calling `Sentry.init` or `window.umami` yourself, scan the map above.
- Do not write your own device-id or browser-info collector, or your own URL scrubber; use `Monitoring.userDeviceId`, `Monitoring.deviceInfo`, and the built-in Sentry scrub.

## Gotchas

- `Monitoring.init` is browser-only. It reads `navigator` (and `window.localStorage` after a grant) through `universal_web`, whose server stubs throw, and an island's `initState` also runs during server pre-rendering, so guard it with `kIsWeb`. The `capture*` calls are safe on the server: `UmamiHandler` is a stub there, and an uninitialized `SentryHandler` does nothing.
- `init` sends a random device id and five attributes (`platform`, `browser_name`, `language`, `screen_width`, `screen_height`) to both handlers: Sentry gets them as the user id and user data, and Umami gets the map as `umami.identify` session data. Leave the Umami option out (or `enabled: false`) when session data needs consent.
- The consent call is per page load: the library keeps no record of consent, so a page that skips `grantStorageConsent()` uses a new in-memory id.
- Before consent the library never touches `localStorage`, so it does not remove a device id that 4.x stored there without consent; that id stays until a grant adopts it or a revoke deletes it.
- Sentry's `beforeSend` cuts `?query` and `#fragment` from every URL in an event: the request URL, query string, and fragment; breadcrumb `url`, `from`, `to`, `http.query`, and `http.fragment` data; the feedback `url`; and every `http`, `https`, `ws`, or `wss` URL (any letter case) inside exception values, messages and their params, breadcrumb messages and data, `transaction`, tags, fingerprint, `extra`, the feedback message, and your own `contexts`. An object in those fields, such as a `Uri` or an exception, is sent as its scrubbed `toString()`. A URL without a scheme in free text, such as `api.io/x?token=s` or `/reset?token=s`, is not caught. User agent, timezone, and device context are kept. See `references/sentry.md`.
- The Sentry option field is named `dns`, but it takes the Sentry DSN.
- `UmamiHandler.initial` adds the tracker when `scriptUrl` and `websiteId` are set, so remove a hand-added Umami `<script>`; calls do nothing while `window.umami` is missing. See `references/umami.md`.
- Errors go to Sentry only, and page views to Umami only.
- `Monitoring` has no public method for a signed-in user; call the handlers' `setupUserIdentifier` directly.
- Code that reaches the browser (`@client` islands and anything they import) never imports `dart:io`, `package:jaspr/server.dart`, or `jaspr_falserver`. Server code may use `dart:io`.
- Write constructors with the type name (`const Foo(...)`, `Foo._()`), never `new(...)`: consuming apps run jaspr_builder 0.23.5, which rejects primary constructors.

## Out of scope

The `sentry` package's own API, Umami dashboards and server setup, and package internals.
