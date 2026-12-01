import 'package:jaspr_falmonitor/lib.dart';
import 'package:jaspr_falmonitor/src/device_id_store.dart';
import 'package:jaspr_falmonitor/src/device_identity.dart';
import 'package:universal_web/web.dart' as web;

class Monitoring {
  const Monitoring._();

  static const _deviceIdStore = DeviceIdStore();

  static String? _userDeviceId;

  /// Returns the device id: random per page until storage consent is granted.
  static String get userDeviceId =>
      _userDeviceId ??= generateDeviceId(Random.secure());

  static Map<String, Object>? _deviceInfo; //
  static Map<String, Object> get deviceInfo => _deviceInfo!; //

  static bool _hasStorageConsent = false;
  static bool _isInitialized = false;

  /// Forgets the device id, consent, and `init` state of this page.
  @visibleForTesting
  static void reset() {
    _userDeviceId = null;
    _deviceInfo = null;
    _hasStorageConsent = false;
    _isInitialized = false;
  }

  static FutureOr<void> init<PRELOAD>({
    SentryAnalyticOption? sentry,
    UmamiAnalyticOption? umami,
  }) async {
    await _initial(sentry: sentry, umami: umami);
    _deviceInfo = await _getDeviceInfo();
    _isInitialized = true;
    if (_hasStorageConsent) _adoptStoredDeviceId();
    await _setupUserIdentifier(userId: userDeviceId, attributes: deviceInfo);
  }

  /// Keeps the device id in `localStorage` from now on, for this page.
  ///
  /// Call it on every page load once the user consents; before `init`, it
  /// applies when `init` runs. Adopts a stored id or stores the current one.
  static Future<void> grantStorageConsent() async {
    _hasStorageConsent = true;
    if (!_isInitialized) return;
    final previousId = userDeviceId;
    _adoptStoredDeviceId();
    if (userDeviceId == previousId) return;
    await _setupUserIdentifier(userId: userDeviceId, attributes: deviceInfo);
  }

  /// Deletes the stored device id and switches to a new in-memory one.
  static Future<void> revokeStorageConsent() async {
    _hasStorageConsent = false;
    _deviceIdStore.delete();
    _userDeviceId = generateDeviceId(Random.secure());
    if (!_isInitialized) return;
    await _setupUserIdentifier(userId: userDeviceId, attributes: deviceInfo);
  }

  static void _adoptStoredDeviceId() {
    final storedId = _deviceIdStore.read();
    if (storedId != null && isDeviceId(storedId)) {
      _userDeviceId = storedId;
      return;
    }
    _deviceIdStore.write(userDeviceId);
  }

  static Future<void> _initial({
    SentryAnalyticOption? sentry,
    UmamiAnalyticOption? umami,
  }) async {
    await Future.wait([
      if (sentry != null) SentryHandler.instance.initial(sentry),
      if (umami != null) UmamiHandler.instance.initial(umami),
    ]);
  }

  static Future<void> _setupUserIdentifier({
    required String userId,
    Map<String, Object>? attributes,
  }) async {
    await Future.wait([
      SentryHandler.instance.setupUserIdentifier(
        userId: userDeviceId,
        attributes: deviceInfo,
      ),
      UmamiHandler.instance.setupUserIdentifier(
        userId: userDeviceId,
        attributes: deviceInfo,
      ),
    ]);
  }

  static Future<void> captureEvent({
    required String type,
    String? name,
    String? screenName,
    Map<String, Object>? eventAttributes,
  }) async {
    await Future.wait([
      SentryHandler.instance.captureEvent(
        type: type,
        name: name,
        screenName: screenName,
        eventAttributes: eventAttributes,
      ),
      UmamiHandler.instance.captureEvent(
        type: type,
        name: name,
        screenName: screenName,
        eventAttributes: eventAttributes,
      ),
    ]);
  }

  static Future<void> captureScreenView(String path, {String? referrer}) async {
    await Future.wait([
      SentryHandler.instance.captureScreenView(path, referrer: referrer),
      UmamiHandler.instance.captureScreenView(path, referrer: referrer),
    ]);
  }

  static Future<void> captureError(
    Object error, {
    StackTrace? stackTrace,
    Map<String, Object>? attributes,
  }) async {
    await Future.wait([
      SentryHandler.instance.captureError(
        error,
        stackTrace: stackTrace,
        attributes: attributes,
      ),
      UmamiHandler.instance.captureError(
        error,
        stackTrace: stackTrace,
        attributes: attributes,
      ),
    ]);
  }

  static Future<Map<String, Object>> _getDeviceInfo() async {
    if (_deviceInfo != null) return _deviceInfo!;

    final Map<String, Object> deviceData;
    try {
      final navigator = web.window.navigator;
      deviceData = deviceAttributes(
        userAgent: navigator.userAgent,
        language: navigator.language,
        screenWidth: web.window.screen.width,
        screenHeight: web.window.screen.height,
      );
    } on Object catch (e) {
      return _deviceInfo = {'error': 'Failed to get device info: $e'};
    }

    return _deviceInfo = deviceData;
  }
}
