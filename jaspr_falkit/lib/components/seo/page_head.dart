import 'package:jaspr_falkit/lib.dart';

/// Route-derived SEO context passed to the `seo` builder of [PageHead].
///
/// Holds the fields computed from the route; everything else (favicon,
/// publisher, imageUrl, siteName, ...) belongs to the app's SEO defaults.
class PageSeoContext {
  const PageSeoContext({
    required this.url,
    required this.canonical,
    required this.alternateLanguageUrls,
    required this.breadcrumbItems,
  });

  final String url;
  final String canonical;
  final List<AlternateLanguageTag> alternateLanguageUrls;
  final List<BreadcrumbItem> breadcrumbItems;
}

/// Emits `<html lang>` and the per-page SEO tags into `<head>`.
///
/// Server-only: `Document.head` is a zero-box directive that must not run
/// during client hydration. Theme classes belong to `ThemeBootScript`.
class PageHead extends StatelessComponent {
  const PageHead({
    required this.languageCode,
    required this.supportedLanguageCodes,
    required this.siteUrl,
    required this.path,
    required this.seo,
    required this.rootBreadcrumbName,
    this.breadcrumbName,
    this.defaultLanguageCode,
    super.key,
  });

  /// Language of the page, set as `<html lang>` and used in breadcrumb URLs.
  final String languageCode;

  /// Language codes that get an `hreflang` alternate link.
  ///
  /// The first path segment counts as a language code only when it is one of
  /// these.
  final List<String> supportedLanguageCodes;

  /// Origin without trailing slash, for example `https://nonthawit.com`.
  final String siteUrl;

  /// Route location starting with `/`, for example `/en/projects/42`.
  ///
  /// Any query or fragment is ignored: URLs use the path part only.
  final String path;

  /// Builds the SEO tags from the route-derived context.
  final SeoMetaTags Function(PageSeoContext seo) seo;

  /// Name of the first breadcrumb (the site root).
  final String rootBreadcrumbName;

  /// Display name for a path segment. Falls back to the segment itself when
  /// this is null or returns null.
  final String? Function(String segment)? breadcrumbName;

  /// Language whose URL `x-default` points at.
  ///
  /// Null takes the first of [supportedLanguageCodes], so every page of one
  /// cluster names the same `x-default` URL.
  final String? defaultLanguageCode;

  @override
  Component build(BuildContext context) {
    final full = '$siteUrl${Uri.parse(path).path}';
    final ctx = PageSeoContext(
      url: full,
      canonical: full,
      alternateLanguageUrls: _alternateLanguageUrls(full),
      breadcrumbItems: _breadcrumbs(),
    );
    return Component.fragment([
      Document.html(attributes: {'lang': languageCode}),
      Document.head(children: [seo(ctx)]),
    ]);
  }

  List<AlternateLanguageTag> _alternateLanguageUrls(String full) {
    final defaultCode =
        defaultLanguageCode ?? supportedLanguageCodes.firstOrNull;
    return [
      for (final code in supportedLanguageCodes)
        AlternateLanguageTag(
          locale: code,
          url: _replaceFirstPathSegment(full, locale: code),
        ),
      AlternateLanguageTag(
        locale: 'x-default',
        url: defaultCode == null
            ? full
            : _replaceFirstPathSegment(full, locale: defaultCode),
      ),
    ];
  }

  bool _isLanguageCode(String segment) =>
      supportedLanguageCodes.contains(segment);

  /// Swaps the language segment on the encoded path, so a malformed escape in
  /// any segment passes through unchanged.
  String _replaceFirstPathSegment(String url, {required String locale}) {
    final uri = Uri.parse(url);
    final segments = uri.path.split('/');
    if (segments.length > 1 && _isLanguageCode(_decodeSegment(segments[1]))) {
      segments[1] = locale;
    }
    return uri.replace(path: segments.join('/')).toString();
  }

  /// Decodes [segment], or keeps it raw when it holds a malformed escape.
  String _decodeSegment(String segment) {
    try {
      return Uri.decodeComponent(segment);
    } on FormatException {
      return segment;
    }
  }

  /// Builds crumbs from the encoded path so the last one equals the page URL.
  List<BreadcrumbItem> _breadcrumbs() {
    final encodedPath = Uri.parse(path).path;
    final segments = encodedPath.split('/').where((seg) => seg.isNotEmpty);
    if (segments.isEmpty) {
      return [];
    }

    final pageSegments = _isLanguageCode(_decodeSegment(segments.first))
        ? segments.skip(1).toList()
        : segments.toList();
    final lastIndex = pageSegments.length - 1;

    return [
      BreadcrumbItem(name: rootBreadcrumbName, url: '$siteUrl/$languageCode'),
      for (var i = 0; i <= lastIndex; i++)
        BreadcrumbItem(
          name: _crumbName(_decodeSegment(pageSegments[i])),
          url: _crumbUrl(
            pageSegments.take(i + 1),
            trailingSlash: i == lastIndex && encodedPath.endsWith('/'),
          ),
        ),
    ];
  }

  String _crumbName(String segment) => breadcrumbName?.call(segment) ?? segment;

  String _crumbUrl(Iterable<String> segments, {required bool trailingSlash}) =>
      '$siteUrl/${[languageCode, ...segments].join('/')}'
      '${trailingSlash ? '/' : ''}';
}
