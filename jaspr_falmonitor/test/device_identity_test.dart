import 'dart:math';

import 'package:jaspr_falmonitor/src/device_identity.dart';
import 'package:test/test.dart';

void main() {
  group('deviceAttributes', () {
    test('returns only the five allowlisted keys', () {
      final attributes = deviceAttributes(
        userAgent: 'Mozilla/5.0 Chrome/120',
        language: 'th',
        screenWidth: 390,
        screenHeight: 844,
      );

      expect(attributes.keys.toSet(), {
        'platform',
        'browser_name',
        'language',
        'screen_width',
        'screen_height',
      });
      expect(attributes['platform'], 'web');
      expect(attributes['browser_name'], 'Chrome');
      expect(attributes['language'], 'th');
      expect(attributes['screen_width'], 390);
      expect(attributes['screen_height'], 844);
    });

    test('F3 browser_name names Chromium Edge and iOS browsers', () {
      const cases = {
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
                '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 '
                'Edg/131.0.0.0':
            'Edge',
        'Mozilla/5.0 (iPhone; CPU iPhone OS 17_7 like Mac OS X) '
                'AppleWebKit/605.1.15 (KHTML, like Gecko) '
                'CriOS/131.0.6778.73 Mobile/15E148 Safari/604.1':
            'Chrome',
        'Mozilla/5.0 (iPhone; CPU iPhone OS 17_7 like Mac OS X) '
                'AppleWebKit/605.1.15 (KHTML, like Gecko) FxiOS/133.0 '
                'Mobile/15E148 Safari/605.1.15':
            'Firefox',
      };

      for (final MapEntry(key: userAgent, value: browser) in cases.entries) {
        final attributes = deviceAttributes(
          userAgent: userAgent,
          language: 'th',
          screenWidth: 1,
          screenHeight: 1,
        );

        expect(attributes['browser_name'], browser, reason: userAgent);
      }
    });
  });

  group('generateDeviceId', () {
    test('returns 32 lowercase hex characters', () {
      expect(generateDeviceId(Random(1)), matches(RegExp(r'^[0-9a-f]{32}$')));
    });

    test('differs between calls on one Random', () {
      final random = Random(1);

      expect(generateDeviceId(random), isNot(generateDeviceId(random)));
    });
  });

  group('isDeviceId', () {
    test('rejects the old timestamp format', () {
      expect(isDeviceId('1700000000000-123456-1a2b3c'), isFalse);
    });

    test('accepts a generated id', () {
      expect(isDeviceId(generateDeviceId(Random(2))), isTrue);
    });
  });
}
