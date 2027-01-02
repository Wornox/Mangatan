import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/services/preview_secure_storage.dart';

void main() {
  test(
    'a test build neither sees nor changes the real app\'s secrets',
    () async {
      final keyring = {'sync_identity': 'real'};
      final storage = PreviewSecureStorage(
        TestFlutterSecureStoragePlatform(keyring),
      );

      expect(await storage.read(key: 'sync_identity', options: {}), isNull);
      expect(
        await storage.containsKey(key: 'sync_identity', options: {}),
        isFalse,
      );
      await storage.write(key: 'sync_identity', value: 'test', options: {});
      expect(await storage.read(key: 'sync_identity', options: {}), 'test');
      expect(await storage.readAll(options: {}), {'sync_identity': 'test'});
      expect(keyring['sync_identity'], 'real');

      await storage.deleteAll(options: {});
      expect(keyring, {'sync_identity': 'real'});
    },
  );
}
