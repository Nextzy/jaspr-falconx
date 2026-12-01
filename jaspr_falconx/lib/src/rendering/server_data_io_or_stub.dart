import 'package:jaspr/server.dart';
import 'package:jaspr_falconx/src/rendering/server_log_io_or_stub.dart';
import 'package:jaspr_falmodel/jaspr_falmodel.dart';

/// Loads data on the server and renders [builder] with it.
///
/// A failed load is written to the server log with [logServerError] (or, when
/// [quietWhen] returns true, one line with [logServerInfo]), sets
/// `cache-control: no-store` on the response so an error page is never
/// cached, then renders [errorBuilder]. `ServerData` sets no status code;
/// the error builder picks one. A [load] that throws counts as a failed
/// load; the exception keeps the thrown object and its type comes from
/// `toException()`, with no `userMessage`. A thrown `DioException` becomes
/// the `NetworkException` that `toException()` builds, with its `statusCode`.
class ServerData<T> extends StatelessComponent {
  /// Creates a server-side data loader.
  const ServerData({
    required this.load,
    required this.builder,
    required this.errorBuilder,
    this.quietWhen,
    super.key,
  });

  /// Loads the data.
  final Future<Result<T>> Function() load;

  /// Builds the content from loaded data.
  final Component Function(BuildContext context, T data) builder;

  /// Builds the content when [load] fails.
  final Component Function(BuildContext context, CommonException error)
  errorBuilder;

  /// Skips the stack trace for a failure the page expects, such as a missing
  /// record. When it returns true for the error, [ServerData] logs one info
  /// line with the exception type and message instead of an error with a
  /// stack trace. The response is the same: `no-store` and [errorBuilder].
  final bool Function(CommonException error)? quietWhen;

  @override
  Component build(BuildContext context) {
    return AsyncBuilder(
      builder: (context) async {
        final result = await _load();
        if (result.isSuccess) {
          return builder(context, result.value);
        }
        final error = result.exception;
        if (quietWhen?.call(error) ?? false) {
          final detail = error.developerMessage ?? error.userMessage ?? '';
          final line =
              'ServerData<$T> load failed: ${error.runtimeType} '
              '[${error.type}] $detail';
          logServerInfo(line.replaceAll(RegExp(r'[\r\n]+'), ' '));
        } else {
          logServerError(
            'ServerData<$T> load failed',
            error: error,
            stackTrace: error.stackTrace,
          );
        }
        context.setHeader('cache-control', 'no-store');
        return errorBuilder(context, error);
      },
    );
  }

  Future<Result<T>> _load() async {
    try {
      return await load();
    } on CommonException catch (e) {
      return Result.failure(e);
    } on Object catch (e, st) {
      final cause = e.toException(stackTrace: st);
      if (cause is NetworkException) return Result.failure(cause);
      return Result.failure(
        CommonException(
          type: cause.type,
          developerMessage: cause.developerMessage,
          originalException: cause.originalException,
          stackTrace: cause.stackTrace,
        ),
      );
    }
  }
}
