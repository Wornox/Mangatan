import 'dart:ffi';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/sync_preference.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/sync_host/sync_host_providers.dart';
import 'package:mangayomi/services/sync_server.dart';
import 'package:mangayomi_sync/mangayomi_sync.dart';

import '../../test_utils/isar_library.dart';

// A device that syncs through a host has no server login. The host this device
// runs is the one host that needs neither the network nor the Rust library.
void main() {
  late Directory directory;
  late ProviderContainer container;
  late MemorySyncStore host;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  setUp(() async {
    directory = Directory.systemTemp.createTempSync('device_sync_wiring');
    isar = await Isar.open(
      appIsarSchemas,
      directory: directory.path,
      name: 'device_sync_wiring_${directory.path.hashCode}',
    );
    isar.writeTxnSync(() {
      isar.settings.putSync(Settings());
      isar.mangas.putSync(
        Manga(
          source: 'Source',
          author: null,
          artist: null,
          genre: [],
          imageUrl: null,
          lang: 'en',
          link: '/title',
          name: 'Title',
          status: Status.ongoing,
          description: null,
          sourceId: 1,
        )..favorite = true,
      );
    });
    host = MemorySyncStore();
    container = ProviderContainer(
      overrides: [
        syncHostEngineProvider.overrideWith((ref) async => SyncEngine(host)),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await isar.close(deleteFromDisk: true);
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });

  void save(SyncPreference preference) =>
      isar.writeTxnSync(() => isar.syncPreferences.putSync(preference));

  /// What the host holds, asked for as a device would.
  List<dynamic> hostManga() =>
      SyncEngine(host).handle({'since': 0})['manga'] as List<dynamic>;

  test('automatic sync runs with a host and no server login', () async {
    save(
      SyncPreference(
        syncId: 1,
        server: SyncPreference.thisDeviceHost,
        syncOn: true,
        autoSyncFrequency: 300,
      ),
    );

    await autoSyncIfDue(container);

    expect(hostManga(), hasLength(1));
    expect(isar.syncPreferences.getSync(1)!.lastSync, isNotNull);
  });

  test('automatic sync skips with neither a login nor a host', () async {
    save(
      SyncPreference(
        syncId: 1,
        server: 'http://127.0.0.1:9',
        syncOn: true,
        autoSyncFrequency: 300,
      ),
    );

    await autoSyncIfDue(container);

    expect(hostManga(), isEmpty);
    expect(isar.syncPreferences.getSync(1)!.lastSync, isNull);
  });
}
