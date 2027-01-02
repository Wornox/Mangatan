import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/download.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/sync_preference.dart';
import 'package:mangayomi/models/track_preference.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/preview_library_copy.dart';
import 'package:mangayomi/services/preview_profile.dart';
import 'package:path/path.dart' as p;

import '../../test_utils/isar_library.dart';

/// A user profile as the installed app has it, with one of everything that
/// must and must not be copied.
class _Real {
  _Real(this.folder);
  final Directory folder;

  String get library => p.join(folder.path, 'Documents', 'Mangayomi');
  String get databases => p.join(library, 'databases');
  String get support =>
      p.join(folder.path, 'AppData', 'Roaming', 'kodjodevf', 'Mangatan');

  File write(String path, [String text = 'x']) => File(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  Future<Isar> open() {
    Directory(databases).createSync(recursive: true);
    return Isar.open(
      appIsarSchemas,
      directory: databases,
      name: 'mangayomiDb',
      inspector: false,
    );
  }
}

Map<String, (int, DateTime)> _state(Directory folder) => {
  for (final file in folder.listSync(recursive: true).whereType<File>())
    file.path: (file.lengthSync(), file.lastModifiedSync()),
};

void main() {
  test('finds a library in the default folder, beside its AppData', () {
    final home = Directory.systemTemp.createTempSync('home');
    addTearDown(() => home.deleteSync(recursive: true));
    final folder = p.join(home.path, 'MangatanSync-data');
    File(p.join(folder, 'databases', 'mangayomiDb.isar'))
        .createSync(recursive: true);
    final support = p.join(
      home.path,
      'AppData',
      'Roaming',
      'kodjodevf',
      'Mangatan',
    );
    Directory(support).createSync(recursive: true);

    final source = LibrarySource.newestIn(home)!;
    expect(source.library.path, folder);
    expect(source.support!.path, support);
  });

  test('the profile on Linux follows the XDG data folder', () {
    String home(Map<String, String> environment) =>
        PreviewProfile.linuxDataHome(environment);
    expect(home({'HOME': '/home/a'}), '/home/a/.local/share');
    expect(home({'HOME': '/home/a', 'XDG_DATA_HOME': '/data'}), '/data');
    expect(
      home({'HOME': '/home/a', 'XDG_DATA_HOME': 'x'}),
      '/home/a/.local/share',
    );
    expect(home({}), isEmpty);
  });

  late Directory temp;
  late _Real real;
  late PreviewProfile profile;

  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  setUp(() async {
    temp = Directory(
      Directory.systemTemp.createTempSync('preview').resolveSymbolicLinksSync(),
    );
    real = _Real(Directory(p.join(temp.path, 'home', 'live')));
    profile = PreviewProfile(Directory(p.join(temp.path, 'profile')));

    final isar = await real.open();
    await isar.writeTxn(() async {
      await isar.syncPreferences.put(
        SyncPreference(
          syncId: 1,
          server: 'https://sync.example',
          authToken: 'secret',
          hostFingerprint: 'fingerprint',
          hostAddresses: ['https://10.0.0.2:1'],
          hostEnabled: true,
          syncYomiServer: 'https://yomi.example',
          syncYomiApiToken: 'secret',
          googleDriveConnected: true,
          syncOn: true,
          autoSyncFrequency: 60,
        ),
      );
      await isar.trackPreferences.put(
        TrackPreference(syncId: 1, oAuth: 'secret'),
      );
      await isar.settings.put(
        Settings()
          ..downloadLocation = ''
          ..autoBackupLocation = p.join(temp.path, 'backups')
          ..jrePath = p.join(real.library, 'extension_server', 'java')
          ..localFolders = [p.join(temp.path, 'books')],
      );
      await isar.chapters.putAll([
        Chapter(
          id: 1,
          mangaId: 1,
          name: 'inside',
          archivePath: p.join(real.library, 'local', 'a.cbz'),
        ),
        Chapter(
          id: 2,
          mangaId: 1,
          name: 'outside',
          archivePath: p.join(temp.path, 'books', 'b.cbz'),
        ),
      ]);
      await isar.downloads.put(
        Download(
          id: 1,
          succeeded: 1,
          failed: 0,
          total: 1,
          isDownload: true,
          isStartDownload: false,
        ),
      );
    });
    await isar.close();

    real
      ..write(p.join(real.databases, 'mining_preferences.hive'))
      ..write(p.join(real.databases, 'mining_preferences.lock'))
      ..write(p.join(real.library, 'extension_server', 'java'))
      ..write(p.join(real.library, 'local', 'a.cbz'))
      ..write(p.join(real.library, 'downloads', 'Manga', '1.jpg'), '12345')
      ..write(p.join(real.library, 'tmp', 'part'))
      ..write(p.join(real.support, 'dictionaries', 'jmdict', 'index'))
      ..write(p.join(real.support, 'flutter_secure_storage.dat'), 'identity')
      ..write(p.join(real.support, 'sync', 'chimahon', 'state'));
  });

  tearDown(() {
    debugIsPreviewBuild = null;
    temp.deleteSync(recursive: true);
  });

  Future<Isar> openCopy() => Isar.open(
    appIsarSchemas,
    directory: p.join(
      profile.library.path,
      'documents',
      'Mangayomi',
      'databases',
    ),
    name: 'mangayomiDb',
    inspector: false,
  );

  Future<void> copy({bool withDownloads = false}) => copyLibraryToPreview(
    source: LibrarySource.inFolder(real.folder)!,
    profile: profile,
    withDownloads: withDownloads,
  );

  test('copies the library and leaves the real one as it was', () async {
    final before = _state(real.folder);
    await copy();
    expect(_state(real.folder), before);

    // Used from the next start on, not before.
    expect(p.basename(profile.library.path), 'library-0');
    await profile.open();
    final library = profile.library.path;
    expect(p.basename(library), 'library-1');

    bool has(String path) =>
        File(p.joinAll([library, ...path.split('/')])).existsSync();
    expect(has('documents/Mangayomi/databases/mangayomiDb.isar'), isTrue);
    expect(
      has('documents/Mangayomi/databases/mining_preferences.hive'),
      isTrue,
    );
    expect(has('documents/Mangayomi/extension_server/java'), isTrue);
    expect(has('support/dictionaries/jmdict/index'), isTrue);

    expect(has('documents/Mangayomi/databases/mangayomiDb.isar-lck'), isFalse);
    expect(has('documents/Mangayomi/downloads/Manga/1.jpg'), isFalse);
    expect(has('documents/Mangayomi/tmp/part'), isFalse);
    // What this device syncs as.
    expect(has('support/flutter_secure_storage.dat'), isFalse);
    expect(Directory(p.join(library, 'support', 'sync')).existsSync(), isFalse);
  });

  test('the copy can not reach the sync server or the trackers', () async {
    await copy();
    await profile.open();
    final isar = await openCopy();
    addTearDown(isar.close);
    await cleanPreviewLibrary(isar, profile.library);

    final sync = (await isar.syncPreferences.get(1))!;
    expect(sync.toJson(), SyncPreference(syncId: 1).toJson());
    expect(await isar.trackPreferences.count(), 0);
  });

  test('paths of the copy lead to the copy', () async {
    await copy();
    await profile.open();
    final isar = await openCopy();
    addTearDown(isar.close);
    await cleanPreviewLibrary(isar, profile.library);

    final library = p.join(profile.library.path, 'documents', 'Mangayomi');
    final settings = (await isar.settings.get(227))!;
    expect(settings.jrePath, p.join(library, 'extension_server', 'java'));
    expect(settings.autoBackupLocation, isEmpty);
    expect(settings.localFolders, [p.join(temp.path, 'books')]);
    expect(
      (await isar.chapters.get(1))!.archivePath,
      p.join(library, 'local', 'a.cbz'),
    );
    expect(
      (await isar.chapters.get(2))!.archivePath,
      p.join(temp.path, 'books', 'b.cbz'),
    );
    // The files were not copied.
    expect(await isar.downloads.count(), 0);
  });

  test('downloads come along when asked', () async {
    final source = LibrarySource.inFolder(real.folder)!;
    expect(await source.downloadsSize(), 5);
    await copy(withDownloads: true);
    await profile.open();
    final isar = await openCopy();
    addTearDown(isar.close);
    await cleanPreviewLibrary(isar, profile.library);
    expect(await isar.downloads.count(), 1);
    expect(
      File(
        p.join(
          profile.library.path,
          'documents',
          'Mangayomi',
          'downloads',
          'Manga',
          '1.jpg',
        ),
      ).existsSync(),
      isTrue,
    );
  });

  test('sync set up in the test build is gone at the next start', () async {
    await copy();
    await profile.open();
    final isar = await openCopy();
    addTearDown(isar.close);
    await cleanPreviewLibrary(isar, profile.library);
    await isar.writeTxn(
      () => isar.syncPreferences.put(
        SyncPreference(syncId: 1, server: 'https://sync.example', syncOn: true),
      ),
    );
    await isar.writeTxn(
      () => isar.trackPreferences.put(TrackPreference(syncId: 2)),
    );
    await cleanPreviewLibrary(isar, profile.library);
    expect((await isar.syncPreferences.get(1))!.server, isNull);
    expect((await isar.syncPreferences.get(1))!.syncOn, isFalse);
    // A tracker login made in the test build stays.
    expect(await isar.trackPreferences.count(), 1);
  });

  test('a new copy replaces the one before', () async {
    await copy();
    await profile.open();
    await copy();
    expect(p.basename(profile.library.path), 'library-1');
    await profile.open();
    expect(p.basename(profile.library.path), 'library-2');
    expect(
      Directory(p.join(profile.root.path, 'library-1')).existsSync(),
      isFalse,
    );
  });

  test('an unfinished copy is never used', () async {
    real.write(p.join(profile.newLibrary().path, 'documents', 'half'));
    await profile.open();
    expect(p.basename(profile.library.path), 'library-0');
    expect(
      Directory(p.join(profile.root.path, 'library-1')).existsSync(),
      isFalse,
    );
  });

  test('links are copied as what they lead to', () async {
    final elsewhere = Directory(p.join(temp.path, 'elsewhere'))..createSync();
    real.write(p.join(elsewhere.path, 'c.cbz'));
    Link(p.join(real.library, 'linked')).createSync(elsewhere.path);
    Link(p.join(real.library, 'loop')).createSync(real.library);
    await copy();
    await profile.open();
    final linked = p.join(
      profile.library.path,
      'documents',
      'Mangayomi',
      'linked',
    );
    expect(FileSystemEntity.isLinkSync(linked), isFalse);
    expect(File(p.join(linked, 'c.cbz')).existsSync(), isTrue);
    expect(Link(p.join(p.dirname(linked), 'loop')).existsSync(), isFalse);
  });

  test('finds the library used last in the home folder', () async {
    final home = real.folder.parent;
    final older = _Real(Directory(p.join(home.path, 'backup')));
    Directory(p.join(older.folder.path, 'AppData')).createSync(recursive: true);
    older
        .write(p.join(older.databases, 'mangayomiDb.isar'))
        .setLastModifiedSync(DateTime(2020));
    // The library shared by other apps, in Documents itself.
    real.write(
      p.join(
        home.path,
        'Documents',
        'Mangayomi',
        'databases',
        'mangayomiDb.isar',
      ),
    );
    expect(LibrarySource.newestIn(home)!.folder.path, real.folder.path);
  });

  test('is not copied while an app has it open', () async {
    final isar = await real.open();
    addTearDown(isar.close);
    await expectLater(
      copy(),
      throwsA(
        isA<LibraryCopyException>().having(
          (error) => error.problem,
          'problem',
          LibraryCopyProblem.inUse,
        ),
      ),
    );
    expect(profile.root.existsSync(), isFalse);
    // Linux locks belong to the process, so there an open database of the
    // same one is not seen.
  }, skip: !Platform.isWindows);
}
