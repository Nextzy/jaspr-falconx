import 'dart:convert';
import 'dart:io';

import 'package:jaspr/server.dart' show visibleForTesting;
import 'package:jaspr_falserver/src/asset_middleware.dart'
    show versionedContextKey;
import 'package:shelf/shelf.dart';

/// One `<url>` entry: [loc], optional hreflang [alternates] keyed by language
/// code, and an optional [lastModified] written as a UTC date.
class SitemapUrl {
  const SitemapUrl({
    required this.loc,
    this.alternates = const {},
    this.lastModified,
  });

  final String loc;
  final Map<String, String> alternates;
  final DateTime? lastModified;
}

/// Renders [urls] as a sitemap XML document, escaping every URL.
String renderSitemap(Iterable<SitemapUrl> urls) {
  final buffer = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln(
      '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" '
      'xmlns:xhtml="http://www.w3.org/1999/xhtml">',
    );
  for (final url in urls) {
    buffer
      ..writeln('<url>')
      ..writeln('<loc>${_escape(url.loc)}</loc>');
    final modified = url.lastModified?.toUtc();
    if (modified != null) {
      buffer.writeln('<lastmod>${_date(modified)}</lastmod>');
    }
    url.alternates.forEach((language, href) {
      buffer.writeln(
        '<xhtml:link rel="alternate" hreflang="${_escape(language)}" '
        'href="${_escape(href)}"/>',
      );
    });
    buffer.writeln('</url>');
  }
  buffer.writeln('</urlset>');
  return buffer.toString();
}

/// Answers GET and HEAD on [path] with the sitemap built by [load].
///
/// Keeps the rendered body for [cacheFor]; requests that miss share one [load].
/// HEAD answers from the cached length. A throwing [load] gives 503 with
/// `retry-after: 60` and is not cached.
/// [now] is the clock; tests replace it.
Middleware sitemapMiddleware(
  Future<Iterable<SitemapUrl>> Function() load, {
  String path = '/sitemap.xml',
  Duration cacheFor = const Duration(minutes: 10),
  @visibleForTesting DateTime Function() now = DateTime.now,
}) {
  final relative = path.startsWith('/') ? path.substring(1) : path;
  final cache = _SitemapCache(load, cacheFor, now);
  return (inner) {
    return (request) async {
      final isRead = request.method == 'GET' || request.method == 'HEAD';
      final isVersioned = request.context.containsKey(versionedContextKey);
      if (!isRead || isVersioned || request.url.path != relative) {
        return inner(request);
      }
      final sitemap = await cache.fresh();
      if (sitemap == null) {
        return Response(503, headers: {'retry-after': '60'});
      }
      return sitemap.respondTo(request.method);
    };
  };
}

/// Holds the rendered sitemap and the one load that may be running.
class _SitemapCache {
  _SitemapCache(this._load, this._cacheFor, this._now);

  final Future<Iterable<SitemapUrl>> Function() _load;
  final Duration _cacheFor;
  final DateTime Function() _now;
  _RenderedSitemap? _cached;
  Future<_RenderedSitemap?>? _inFlight;

  /// Returns the cached sitemap, or the result of the shared load; `null`
  /// when that load failed.
  Future<_RenderedSitemap?> fresh() {
    final current = _cached;
    if (current != null && _now().isBefore(current.expiresAt)) {
      return Future.value(current);
    }
    // Clear after the assignment: a load that throws at once ends first.
    return _inFlight ??= _refresh().whenComplete(() => _inFlight = null);
  }

  Future<_RenderedSitemap?> _refresh() async {
    try {
      final rendered = _RenderedSitemap(
        utf8.encode(renderSitemap(await _load())),
        expiresAt: _now().add(_cacheFor),
      );
      _cached = rendered;
      return rendered;
    } on Object catch (error) {
      final message = '$error'.replaceAll(RegExp(r'\s*[\r\n]+\s*'), ' ');
      stderr.writeln('sitemap load failed: $message');
      return null;
    }
  }
}

/// The encoded sitemap body and the time it stops being served.
class _RenderedSitemap {
  const _RenderedSitemap(this._bytes, {required this.expiresAt});

  final List<int> _bytes;
  final DateTime expiresAt;

  Response respondTo(String method) {
    const contentType = 'application/xml; charset=utf-8';
    if (method != 'HEAD') {
      return Response.ok(_bytes, headers: {'content-type': contentType});
    }
    // An empty stream has no length of its own, so shelf keeps this header.
    return Response.ok(
      const Stream<List<int>>.empty(),
      headers: {
        'content-type': contentType,
        'content-length': '${_bytes.length}',
      },
    );
  }
}

String _date(DateTime utc) {
  String two(int value) => value.toString().padLeft(2, '0');
  final year = utc.year.toString().padLeft(4, '0');
  return '$year-${two(utc.month)}-${two(utc.day)}';
}

String _escape(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');
