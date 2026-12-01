/// Returns the first non-empty segment of [path] when it is in [supported].
///
/// Any query string or fragment on [path] is ignored.
String? localeFromPath(String path, Iterable<String> supported) {
  final pathOnly = path.substring(0, _queryOrFragmentStart(path));
  for (final segment in pathOnly.split('/')) {
    if (segment.isEmpty) continue;
    return supported.contains(segment) ? segment : null;
  }
  return null;
}

/// Returns [path] with its locale segment set to [toCode].
///
/// Replaces the first segment when it is in [supported], otherwise prefixes
/// [toCode]. Keeps the `?query` and `#fragment`.
String switchLocalePath(
  String path,
  String toCode,
  Iterable<String> supported,
) {
  final end = _queryOrFragmentStart(path);
  final suffix = path.substring(end);
  final segments = path
      .substring(0, end)
      .split('/')
      .where((s) => s.isNotEmpty)
      .toList();
  if (segments.isNotEmpty && supported.contains(segments.first)) {
    segments.removeAt(0);
  }
  return '/${[toCode, ...segments].join('/')}$suffix';
}

/// Picks the best locale from an `Accept-Language` header value.
///
/// Languages are ranked by q-value (ties keep header order); a region subtag
/// is dropped (`th-TH` matches `th`). Languages with q=0, or a q-value outside
/// the RFC 9110 grammar (`NaN`, `1.5`, `0.1234`), are refused. Returns
/// [fallback] when nothing matches.
String pickLocale(
  String? acceptLanguage,
  Iterable<String> supported, {
  required String fallback,
}) {
  if (acceptLanguage == null || acceptLanguage.trim().isEmpty) return fallback;

  final candidates = <({String language, double q, int order})>[];
  var order = 0;
  for (final part in acceptLanguage.split(',')) {
    final pieces = part.split(';');
    final tag = pieces.first.trim().toLowerCase();
    if (tag.isEmpty) continue;
    var q = 1.0;
    for (final param in pieces.skip(1)) {
      final kv = param.split('=');
      if (kv.length == 2 && kv[0].trim().toLowerCase() == 'q') {
        q = _parseQValue(kv[1].trim());
      }
    }
    if (q <= 0) continue;
    candidates.add((language: tag.split('-').first, q: q, order: order++));
  }

  candidates.sort((a, b) {
    final byQ = b.q.compareTo(a.q);
    return byQ != 0 ? byQ : a.order.compareTo(b.order);
  });

  for (final candidate in candidates) {
    if (supported.contains(candidate.language)) return candidate.language;
  }
  return fallback;
}

/// RFC 9110 section 12.4.2 `qvalue`: `0` to `1` with at most three decimals.
final _qValueGrammar = RegExp(r'^(0(\.\d{0,3})?|1(\.0{0,3})?)$');

/// Returns [value] as a q-value, or 0 when it is not an RFC `qvalue`.
double _parseQValue(String value) {
  if (!_qValueGrammar.hasMatch(value)) return 0;
  return double.tryParse(value) ?? 0;
}

/// Returns the index of the first `?` or `#` in [path], else its length.
int _queryOrFragmentStart(String path) {
  final query = path.indexOf('?');
  final fragment = path.indexOf('#');
  if (query == -1 && fragment == -1) return path.length;
  if (query == -1) return fragment;
  if (fragment == -1) return query;
  return query < fragment ? query : fragment;
}
