import 'dart:ffi';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/sync_preference.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/repositories/chapter_repository.dart';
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

  test('a timer tick a little short of the interval still syncs', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    save(
      SyncPreference(
        syncId: 1,
        server: SyncPreference.thisDeviceHost,
        syncOn: true,
        autoSyncFrequency: 60,
        lastSync: now - 58000,
      ),
    );

    await autoSyncIfDue(container);

    expect(hostManga(), hasLength(1));
  });

  test('a finished chapter reaches the host; a pulled one stays', () async {
    save(
      SyncPreference(
        syncId: 1,
        server: SyncPreference.thisDeviceHost,
        syncOn: true,
      ),
    );
    final mangaId = isar.mangas.where().findFirstSync()!.id!;
    isar.writeTxnSync(
      () => isar.chapters.putSync(
        Chapter(mangaId: mangaId, name: 'One', url: '/one')
          ..manga.value = isar.mangas.getSync(mangaId),
      ),
    );
    final changes = container.read(libraryChangeSyncProvider(1));
    await changes.start(isar);

    final chapter = isar.chapters.where().findFirstSync()!;
    await chapterRepository.save(chapter..isRead = true);
    await Future<void>.delayed(const Duration(seconds: 5));

    final held =
        SyncEngine(host).handle({'since': 0})['chapters'] as List<dynamic>;
    expect((held.single as Map)['isRead'], isTrue);
    final first = isar.syncPreferences.getSync(1)!.lastSync!;

    // Another device marks it unread; pulling that must not sync once more.
    final row = Map<String, dynamic>.from(held.single as Map);
    SyncEngine(host).handle({
      'since': 0,
      'chapters': [
        row
          ..['isRead'] = false
          ..['updatedAt'] = (row['updatedAt'] as int) + 1000,
      ],
    });
    await container
        .read(syncServerProvider(syncId: 1).notifier)
        .startSync(null, true);
    final pulled = isar.syncPreferences.getSync(1)!.lastSync!;
    expect(pulled, greaterThan(first));
    expect(isar.chapters.where().findFirstSync()!.isRead, isFalse);
    await Future<void>.delayed(const Duration(seconds: 5));
    expect(isar.syncPreferences.getSync(1)!.lastSync, pulled);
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
