import 'package:jaspr_falserver/src/asset_version.dart';
import 'package:jaspr_falserver/src/cache_header_policy.dart';
import 'package:jaspr_falserver/src/file_extension.dart';
import 'package:shelf/shelf.dart';

/// Context key [assetMiddleware] sets on a request it rewrote from a
/// versioned URL, so dynamic middleware can refuse to serve it.
const versionedContextKey = 'jaspr_falserver.versioned';

const _noStore = 'no-store';

const Set<String> _versionedExtensions = {
  'js', 'mjs', 'css', 'map', 'wasm', //
  ...imageExtensions,
  ...fontExtensions,
};

/// Serves `_v/<id>/<rest>` from `<rest>` and sets `Cache-Control` through
/// [policy]. A header the inner handler already set is kept.
///
/// Only an asset is versioned: when the extension of `<rest>` is not a script,
/// stylesheet, source map, wasm, image, or font extension, the middleware
/// answers 404 with `no-store` and never calls the inner handler. Otherwise a
/// page route (`_v/<id>/en/profile`, or `_v/<id>/en/about.html` that Jaspr
/// renders too) would be served under a versioned URL and marked `immutable`.
///
/// A response to a `_v/` request that says it is `text/html` gets `no-store`,
/// whatever its path looks like.
///
/// A page request with an `authorization` header, or a cookie named in
/// `policy.sessionCookieNames`, gets `private, no-store`.
Middleware assetMiddleware({
  required String? buildId,
  CacheHeaderPolicy policy = const CacheHeaderPolicy(),
}) {
  return (inner) {
    return (request) async {
      final path = request.url.path;
      final split = splitVersion(path);
      if (split != null &&
          !_versionedExtensions.contains(fileExtensionOf(split.rest))) {
        return Response.notFound(
          'Not Found',
          headers: {'cache-control': _noStore},
        );
      }
      final forwarded = split == null
          ? request
          : Request(
              request.method,
              request.requestedUri.replace(path: '/${split.rest}'),
              body: request.read(),
              headers: request.headers,
              context: {...request.context, versionedContextKey: true},
              protocolVersion: request.protocolVersion,
            );

      final response = await inner(forwarded);
      final existing = response.headers['cache-control'];
      final header = split != null && _isHtml(response) && existing == null
          ? _noStore
          : policy.headerFor(
              path: path,
              method: request.method,
              statusCode: response.statusCode,
              hasSetCookie: response.headers.containsKey('set-cookie'),
              hasCredentials: _hasCredentials(
                request,
                policy.sessionCookieNames,
              ),
              existing: existing,
              buildId: buildId,
            );
      return header == null
          ? response
          : response.change(headers: {'cache-control': header});
    };
  };
}

bool _isHtml(Response response) => response.mimeType == 'text/html';

bool _hasCredentials(Request request, Set<String> sessionCookieNames) {
  final authorization = request.headers['authorization'];
  if (authorization != null && authorization.trim().isNotEmpty) return true;
  final cookieLines = request.headersAll['cookie'];
  if (cookieLines == null || sessionCookieNames.isEmpty) return false;
  // Reads every Cookie line, and splits a `,` join as well as `;`.
  return cookieLines
      .expand((line) => line.split(RegExp('[;,]')))
      .map((pair) => pair.split('=').first.trim())
      .any(sessionCookieNames.contains);
}
