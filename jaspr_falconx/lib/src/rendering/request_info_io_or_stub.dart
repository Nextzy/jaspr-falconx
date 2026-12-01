import 'package:jaspr/server.dart';

/// Returns the request header [name] (case-insensitive), or null if absent.
///
/// Returns null outside a server render, such as under `testComponents`.
String? requestHeader(BuildContext context, String name) {
  if (!_isServerRender(context)) return null;
  return context.headers[name.toLowerCase()];
}

/// Sets the HTTP status code of the response being rendered.
///
/// Does nothing outside a server render.
void setResponseStatus(BuildContext context, int statusCode) {
  if (!_isServerRender(context)) return;
  context.setStatusCode(statusCode);
}

/// Sets the response header [name] to [value] on the response being
/// rendered.
///
/// Does nothing outside a server render.
void setResponseHeader(BuildContext context, String name, String value) {
  if (!_isServerRender(context)) return;
  context.setHeader(name, value);
}

/// Marks the response being rendered as never cacheable
/// (`cache-control: no-store`).
///
/// Call it when a page renders with incomplete data, so neither a browser nor
/// a CDN keeps the degraded page. The asset middleware keeps a header the
/// render already set. Does nothing outside a server render.
void markNotCacheable(BuildContext context) {
  setResponseHeader(context, 'cache-control', 'no-store');
}

/// Whether the [context] renders on the server.
///
/// Jaspr's request accessors cast the binding to `ServerAppBinding`, which
/// throws under `testComponents`; that VM test binding takes this file too.
bool _isServerRender(BuildContext context) =>
    context.binding is ServerAppBinding;
