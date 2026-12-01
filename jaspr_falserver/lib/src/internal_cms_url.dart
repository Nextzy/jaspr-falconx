import 'dart:async';
import 'dart:io';

/// The canonical form of [value], or null when it is empty or not an absolute
/// `http`/`https` URL with a host.
///
/// Trims whitespace, normalizes through `Uri` (lowercase scheme and host,
/// upper-case percent escapes, no default port), and removes one trailing `/`.
String? validInternalCmsUrl(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      !uri.hasAuthority ||
      uri.host.isEmpty ||
      (uri.scheme != 'http' && uri.scheme != 'https')) {
    return null;
  }
  final canonical = uri.toString();
  return canonical.endsWith('/')
      ? canonical.substring(0, canonical.length - 1)
      : canonical;
}

/// Chooses the CMS base URL for the server's own calls, checking first that
/// the private URL answers.
///
/// Uses a valid internal URL only when [probe] reports it reachable. When
/// [internalUrl] is unset or malformed, [probe] is not called. When the
/// probe fails, says no, or throws, [log] gets one line naming the reason and
/// the result is [publicUrl], so an unreachable private network never turns
/// every page into a 503.
///
/// The user info (`user:password@`) of [internalUrl], encoded or decoded,
/// never reaches [log]; an error text that names the URL loses it.
Future<String> resolveServerCmsBaseUrl({
  required String publicUrl,
  String? internalUrl,
  required Future<bool> Function(String baseUrl) probe,
  void Function(String message)? log,
}) async {
  final internal = validInternalCmsUrl(internalUrl);
  final secrets = _userInfoForms(internal);
  String withoutUserInfo(String text) =>
      secrets.fold(text, (text, form) => text.replaceAll('$form@', ''));
  void logWithoutUserInfo(String message) =>
      log?.call(withoutUserInfo(message));

  if (internal == null) {
    if (internalUrl != null && internalUrl.trim().isNotEmpty) {
      logWithoutUserInfo(
        'The internal CMS URL is not an absolute http(s) URL; '
        'using the public CMS URL',
      );
    }
    return publicUrl;
  }
  try {
    if (await probe(internal)) return internal;
    logWithoutUserInfo(
      'The internal CMS URL did not answer the health probe; '
      'using the public CMS URL',
    );
  } on Object catch (error) {
    logWithoutUserInfo(
      'The internal CMS URL probe failed '
      // Redact before collapsing whitespace: a password may hold some.
      '(${withoutUserInfo(error.toString()).replaceAll(RegExp(r'\s+'), ' ')}); '
      'using the public CMS URL',
    );
  }
  return publicUrl;
}

/// The user info of [url] as `Uri` prints it and as `Uri.decodeComponent`
/// reads it; empty when [url] is null or has none.
Set<String> _userInfoForms(String? url) {
  final userInfo = url == null ? '' : Uri.parse(url).userInfo;
  if (userInfo.isEmpty) return const {};
  try {
    return {userInfo, Uri.decodeComponent(userInfo)};
  } on FormatException {
    return {userInfo};
  }
}

/// Whether `GET <baseUrl><path>` answers 200 within [timeout] in total
/// (connect, request, response and body).
///
/// Throws `StateError('HTTP <code>')` on another status, and throws on a
/// network error or a timeout; the caller logs the reason.
Future<bool> pingOk(
  String baseUrl, {
  String path = '/server/ping',
  Duration timeout = const Duration(seconds: 2),
}) async {
  final client = HttpClient();
  try {
    return await _ping(client, baseUrl, path).timeout(timeout);
  } finally {
    // Aborts any work a timeout left running.
    client.close(force: true);
  }
}

Future<bool> _ping(HttpClient client, String baseUrl, String path) async {
  final request = await client.getUrl(Uri.parse('$baseUrl$path'));
  final response = await request.close();
  await response.drain<void>();
  if (response.statusCode == 200) return true;
  throw StateError('HTTP ${response.statusCode}');
}
