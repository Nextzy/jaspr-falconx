import 'package:jaspr/jaspr.dart';
import 'package:jaspr_falconx/jaspr_falconx.dart';
import 'package:jaspr_test/jaspr_test.dart';

void main() {
  group('F2 helpers act as in the browser under testComponents', () {
    final helpers = <String, void Function(BuildContext context)>{
      'setResponseStatus': (c) => setResponseStatus(c, 404),
      'setResponseHeader': (c) => setResponseHeader(c, 'x-a', 'b'),
      'markNotCacheable': markNotCacheable,
      'applyPageErrorStatus': (c) => applyPageErrorStatus(
        c,
        const CommonException(type: SystemErrorType.unexpected),
      ),
    };

    testComponents('requestHeader returns null', (tester) async {
      String? header = 'unset';
      tester.pumpComponent(
        Builder(
          builder: (context) {
            header = requestHeader(context, 'accept-language');
            return const Component.text('x');
          },
        ),
      );
      expect(header, isNull);
    });

    for (final entry in helpers.entries) {
      testComponents('${entry.key} does nothing', (tester) async {
        var ran = false;
        tester.pumpComponent(
          Builder(
            builder: (context) {
              entry.value(context);
              ran = true;
              return const Component.text('x');
            },
          ),
        );
        expect(ran, isTrue);
      });
    }
  });
}
