import 'package:jaspr_falmonitor/lib.dart';
import 'package:sentry/sentry.dart';

class SentryAnalyticOption extends AnalyticOption {
  const SentryAnalyticOption({
    super.enabled,
    required this.dns,
    this.sendDefaultPii = false,
    this.beforeSend,
  });

  final String dns;
  final bool sendDefaultPii;

  /// Runs after the built-in scrub has cut URL queries and fragments.
  ///
  /// Return `null` to drop the event.
  final BeforeSendCallback? beforeSend;
}
