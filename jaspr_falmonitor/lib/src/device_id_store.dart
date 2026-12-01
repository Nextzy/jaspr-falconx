import 'package:jaspr_falmonitor/lib.dart';
import 'package:universal_web/web.dart' as web;

const _storageKey = 'monitoring_device_id';

/// Reads and writes the device id in `localStorage`, never throwing.
///
/// A browser that blocks site data throws on any `localStorage` access; each
/// call logs that and falls back, so monitoring keeps its in-memory id.
class DeviceIdStore {
  const DeviceIdStore();

  /// Returns the stored id, or `null` when none is stored or storage fails.
  String? read() {
    try {
      return web.window.localStorage.getItem(_storageKey);
    } on Object catch (error, stackTrace) {
      _logStorageError(error, stackTrace);
      return null;
    }
  }

  /// Stores [id]; returns `false` when storage fails.
  bool write(String id) {
    try {
      web.window.localStorage.setItem(_storageKey, id);
      return true;
    } on Object catch (error, stackTrace) {
      _logStorageError(error, stackTrace);
      return false;
    }
  }

  /// Removes the stored id.
  void delete() {
    try {
      web.window.localStorage.removeItem(_storageKey);
    } on Object catch (error, stackTrace) {
      _logStorageError(error, stackTrace);
    }
  }

  void _logStorageError(Object error, StackTrace stackTrace) => Log.w(
    'localStorage is unavailable; keeping the in-memory device id',
    error: error,
    stackTrace: stackTrace,
  );
}
