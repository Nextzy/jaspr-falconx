import 'package:sentry/sentry.dart';

final _queryOrFragment = RegExp('[?#]');

/// Matches an `http`, `https`, `ws`, or `wss` URL inside free text.
///
/// The match ends only at whitespace or at `"`, `<`, or `>`, which both
/// WHATWG URL serialization and Dart's `Uri` always escape in a query or
/// fragment. A backtick is not a stop: browsers leave it raw in a query. Any
/// earlier stop would leave the rest of a query behind, so trailing
/// punctuation after a URL with a query is cut with it.
final _urlInText = RegExp(r'(?:https?|wss?)://[^\s"<>]+', caseSensitive: false);

const _breadcrumbUrlKeys = {'url', 'from', 'to'};
const _breadcrumbDroppedKeys = {'http.query', 'http.fragment'};

/// Context keys Sentry stores as typed objects; feedback is scrubbed apart.
const _typedContextKeys = <String>{
  SentryDevice.type,
  SentryOperatingSystem.type,
  SentryApp.type,
  SentryBrowser.type,
  SentryCulture.type,
  SentryGpu.type,
  SentryResponse.type,
  SentryTraceContext.type,
  SentryFeedback.type,
  SentryRuntime.listType,
  SentryFeatureFlags.type,
};

/// Returns [url] cut at its first `?` or `#`.
String scrubUrl(String url) {
  final cut = url.indexOf(_queryOrFragment);
  return cut < 0 ? url : url.substring(0, cut);
}

/// Cuts the query and fragment from every URL in [event], in place.
///
/// Free text loses them only from URLs with an `http`, `https`, `ws`, or
/// `wss` scheme. Other objects in free-text fields become their `toString()`.
SentryEvent scrubEvent(SentryEvent event) {
  _scrubRequest(event.request);
  _scrubMessage(event.message);
  for (final exception in event.exceptions ?? const <SentryException>[]) {
    exception.value = _scrubNullableText(exception.value);
  }
  event
    ..breadcrumbs?.forEach(_scrubBreadcrumb)
    ..transaction = _scrubNullableText(event.transaction)
    ..tags = event.tags?.map((key, value) => MapEntry(key, _scrubText(value)))
    ..fingerprint = event.fingerprint?.map(_scrubText).toList()
    // Apps can still fill the deprecated `extra`, so it is scrubbed too.
    // ignore: deprecated_member_use
    ..extra = _scrubNullableMap(event.extra);
  _scrubContexts(event.contexts);
  return event;
}

void _scrubRequest(SentryRequest? request) {
  if (request == null) return;
  request
    ..url = _scrubNullableUrl(request.url)
    ..queryString = null
    ..fragment = null;
}

void _scrubMessage(SentryMessage? message) {
  if (message == null) return;
  message
    ..formatted = _scrubText(message.formatted)
    ..template = _scrubNullableText(message.template)
    ..params = message.params?.map(_scrubValue).toList();
}

void _scrubBreadcrumb(Breadcrumb breadcrumb) {
  breadcrumb
    ..message = _scrubNullableText(breadcrumb.message)
    ..data = _scrubBreadcrumbData(breadcrumb.data);
}

Map<String, dynamic>? _scrubBreadcrumbData(Map<String, dynamic>? data) {
  if (data == null) return null;
  return {
    for (final MapEntry(:key, :value) in data.entries)
      if (!_breadcrumbDroppedKeys.contains(key))
        key: _breadcrumbUrlKeys.contains(key) && value != null
            ? scrubUrl(value.toString())
            : _scrubValue(value),
  };
}

void _scrubContexts(Contexts contexts) {
  final feedback = contexts.feedback;
  if (feedback != null) {
    feedback
      ..url = _scrubNullableUrl(feedback.url)
      ..message = _scrubText(feedback.message);
  }
  for (final key in contexts.keys.toList()) {
    if (_typedContextKeys.contains(key)) continue;
    contexts[key] = _scrubValue(contexts[key]);
  }
}

Map<String, dynamic>? _scrubNullableMap(Map<String, dynamic>? map) {
  if (map == null) return null;
  return {
    for (final MapEntry(:key, :value) in map.entries) key: _scrubValue(value),
  };
}

/// Scrubs a free-text value, turning any object JSON cannot hold into text.
///
/// Sentry writes such an object as its `toString()`, so that text is scrubbed.
Object? _scrubValue(Object? value) => switch (value) {
  null || num() || bool() => value,
  final String text => _scrubText(text),
  final Map<Object?, Object?> map => {
    for (final MapEntry(:key, :value) in map.entries) key: _scrubValue(value),
  },
  final List<Object?> list => list.map(_scrubValue).toList(),
  _ => _scrubText(value.toString()),
};

String? _scrubNullableUrl(String? url) => url == null ? null : scrubUrl(url);

String? _scrubNullableText(String? text) =>
    text == null ? null : _scrubText(text);

String _scrubText(String text) => text.replaceAllMapped(
  _urlInText,
  (match) => scrubUrl(text.substring(match.start, match.end)),
);
