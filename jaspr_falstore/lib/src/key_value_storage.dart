import 'package:jaspr/jaspr.dart';
import 'package:jaspr_falstore/lib.dart';
import 'package:universal_web/web.dart' as web;

/// A singleton class that provides key-value storage functionality for web
/// applications.
///
/// This class wraps the browser's localStorage API and provides a simple
/// interface for storing, retrieving, and managing key-value pairs on the
/// client side.
///
/// Note: This storage is only available in web environments (when kIsWeb is
/// true). A browser that blocks site data throws on any `localStorage` access;
/// each method logs that and gives its no-storage result instead.
class KeyValueStorage {
  const KeyValueStorage._singleton();

  static const KeyValueStorage instance = KeyValueStorage._singleton();

  /// Saves a value with the specified key to localStorage.
  ///
  /// Returns true if the save was successful, false otherwise.
  /// Returns false if data is null, if not running in a web environment, or if
  /// the browser blocks storage or its quota is full.
  bool save(String key, {required String? data}) {
    if (kIsWeb) {
      // Use on client only
      if (data == null) return false;
      try {
        web.window.localStorage.setItem(key, data);
        return true;
      } on Object catch (error, stackTrace) {
        _logStorageError(error, stackTrace);
        return false;
      }
    } else {
      return false;
    }
  }

  /// Loads a value from localStorage for the specified key.
  ///
  /// Returns null if the key doesn't exist, if not running in a web
  /// environment, or if the browser blocks storage.
  String? load(String key) {
    if (kIsWeb) {
      // Use on client only
      try {
        return web.window.localStorage.getItem(key);
      } on Object catch (error, stackTrace) {
        _logStorageError(error, stackTrace);
        return null;
      }
    }

    return null;
  }

  /// Loads a value from localStorage with a fallback default value.
  ///
  /// If the key doesn't exist, the environment is not web, or the browser
  /// blocks storage, returns the provided defaultData.
  String loadSafe(String key, {required String defaultData}) {
    if (kIsWeb) {
      // Use on client only
      return load(key) ?? defaultData;
    } else {
      return defaultData;
    }
  }

  /// Deletes a single key-value pair from localStorage.
  void delete({required String key}) {
    if (kIsWeb) {
      // Use on client only
      try {
        web.window.localStorage.removeItem(key);
      } on Object catch (error, stackTrace) {
        _logStorageError(error, stackTrace);
      }
    }
  }

  /// Clears all key-value pairs from localStorage.
  void deleteAll() {
    if (kIsWeb) {
      // Use on client only
      try {
        web.window.localStorage.clear();
      } on Object catch (error, stackTrace) {
        _logStorageError(error, stackTrace);
      }
    }
  }

  void _logStorageError(Object error, StackTrace stackTrace) => Log.w(
    'localStorage is unavailable',
    error: error,
    stackTrace: stackTrace,
  );
}
