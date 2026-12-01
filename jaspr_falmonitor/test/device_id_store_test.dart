import 'package:jaspr_falmonitor/src/device_id_store.dart';
import 'package:test/test.dart';

// On the VM, universal_web's `window` throws like a browser that blocks
// site data, so this run exercises the unavailable-storage path.
void main() {
  test('every call swallows a storage error', () {
    const store = DeviceIdStore();

    expect(store.read(), isNull);
    expect(store.write('0' * 32), isFalse);
    expect(store.delete, returnsNormally);
  });
}
