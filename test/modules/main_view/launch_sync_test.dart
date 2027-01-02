import 'dart:ffi';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/sync_preference.dart';
import 'package:mangayomi/modules/main_view/launch_sync.dart';
import 'package:mangayomi/providers/security_state_provider.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/providers/sync_providers.dart';
import 'package:mangayomi/services/sync_host/sync_host_providers.dart';
import 'package:mangayomi/services/sync_server.dart';
import 'package:mangayomi_sync/mangayomi_sync.dart';

import '../../test_utils/isar_library.dart';

void main() {
  late Directory directory;
  late ProviderContainer container;
  late MemorySyncStore host;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // Real connections: the tests below reach a server on this machine.
    HttpOverrides.global = null;
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  ProviderContainer newContainer({bool? reachable}) => ProviderContainer(
    overrides: [
      syncHostEngineProvider.overrideWith((ref) async => SyncEngine(host)),
      if (reachable != null)
        syncReachableProvider.overrideWithValue((_) async => reachable),
    ],
  );

  setUp(() async {
    SyncServer.resetForTest();
    directory = Directory.systemTemp.createTempSync('launch_sync');
    isar = await Isar.open(
      appIsarSchemas,
      directory: directory.path,
      name: 'launch_sync_${directory.path.hashCode}',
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
    container = newContainer();
  });

  tearDown(() async {
    container.dispose();
    await isar.close(deleteFromDisk: true);
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });

  void save(SyncPreference preference) =>
      isar.writeTxnSync(() => isar.syncPreferences.putSync(preference));

  SyncPreference hosted({bool syncOn = true}) => SyncPreference(
    syncId: 1,
    server: SyncPreference.thisDeviceHost,
    syncOn: syncOn,
    // Just synced, and automatic sync off: the start syncs all the same.
    lastSync: DateTime.now().millisecondsSinceEpoch,
  );

  List<dynamic> hostManga() =>
      SyncEngine(host).handle({'since': 0})['manga'] as List<dynamic>;

  Future<void> launch() => container.read(launchSyncProvider)();

  Future<HttpServer> serve(List<String> paths, int status) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      paths.add('${request.method} ${request.uri.path}');
      request.response
        ..statusCode = status
        ..close();
    });
    addTearDown(() => server.close(force: true));
    return server;
  }

  test('syncs at start with automatic sync off', () async {
    save(hosted());
    await launch();
    expect(hostManga(), hasLength(1));
  });

  test('does nothing with sync off or not set up', () async {
    save(hosted(syncOn: false));
    await launch();
    container.dispose();
    container = newContainer();
    save(SyncPreference(syncId: 1, syncOn: true));
    await launch();
    expect(hostManga(), isEmpty);
  });

  test('does not sync when the other end does not answer', () async {
    container.dispose();
    container = newContainer(reachable: false);
    save(hosted());
    await launch();
    expect(hostManga(), isEmpty);
  });

  test('waits for the app lock', () async {
    isar.writeTxnSync(
      () => isar.settings.putSync(Settings()..appLockEnabled = true),
    );
    save(hosted());
    final done = launch();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(hostManga(), isEmpty);
    container.read(appUnlockedStateProvider.notifier).unlock();
    await done;
    expect(hostManga(), hasLength(1));
  });

  test('leaves a restore alone', () async {
    save(hosted());
    container.listen(restoreSyncGuardProvider, (_, _) {});
    container.read(restoreSyncGuardProvider.notifier).start();
    await launch();
    expect(hostManga(), isEmpty);
  });

  group('whether the server answers', () {
    Future<bool> reachable(SyncPreference preference) {
      save(preference);
      return container.read(syncReachableProvider)(preference);
    }

    SyncPreference native(String server) =>
        SyncPreference(syncId: 1, server: server, authToken: 't', syncOn: true);
    SyncPreference yomi(String server) => SyncPreference(
      syncId: 1,
      syncMode: SyncMode.chimahon,
      syncYomiServer: server,
      syncYomiApiToken: 't',
      syncOn: true,
    );

    test('a native sync server', () async {
      final paths = <String>[];
      final server = await serve(paths, 200);
      final url = 'http://127.0.0.1:${server.port}';
      expect(await reachable(native(url)), isTrue);
      expect(paths, ['GET /api/account/settings']);
    });

    test('a native sync server that is off', () async {
      expect(await reachable(native('http://127.0.0.1:9')), isFalse);
    });

    test('a Chimahon server, even one that refuses', () async {
      final paths = <String>[];
      final server = await serve(paths, 401);
      final url = 'http://127.0.0.1:${server.port}';
      expect(await reachable(yomi(url)), isTrue);
      expect(await reachable(yomi('http://127.0.0.1:9')), isFalse);
      expect(await reachable(yomi('not an address')), isFalse);
    });
  });
}
