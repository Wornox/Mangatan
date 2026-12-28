import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/app_folders.dart';
import 'package:mangayomi/services/perf/benchmark_data_root.dart';
import 'package:mangayomi/services/preview_profile.dart';
import 'package:path/path.dart' as p;
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import '../test_utils/isar_library.dart';

void main() {
  late Directory temp;
  late String home;
  late String documents;
  final storage = StorageProvider();

  void library(String folder) =>
      File(p.join(folder, 'databases', 'mangayomiDb.isar'))
          .createSync(recursive: true);

  Matcher refuses(DataFolderProblem problem) => throwsA(
    isA<DataFolderException>().having((e) => e.problem, 'problem', problem),
  );

  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  setUp(() {
    temp = Directory.systemTemp.createTempSync('app-folders');
    home = p.join(temp.path, 'home');
    documents = p.join(temp.path, 'documents');
    PathProviderPlatform.instance = BenchmarkPathProvider(temp.path);
    AppFolders.debugCanMoveData = true;
    AppFolders.debugHome = home;
    AppFolders.debugReset();
  });

  tearDown(() {
    AppFolders.debugCanMoveData = null;
    AppFolders.debugHome = null;
    AppFolders.debugReset();
    debugIsPreviewBuild = null;
    temp.deleteSync(recursive: true);
  });

  group('without a choice', () {
    test(
      'a new library goes to MangatanSync-data in the user folder',
      () async {
        final folder = p.join(home, 'MangatanSync-data');
        expect((await storage.getDefaultDirectory())!.path, folder);
        expect(
          (await storage.getDirectory(settings: Settings()))!.path,
          folder,
        );
        expect(
          (await storage.getDatabaseDirectory())!.path,
          p.join(folder, 'databases'),
        );
        expect(
          (await storage.getExtensionServerDirectory()).path,
          p.join(folder, 'extension_server'),
        );
      },
    );

    test('a library from before stays in use', () async {
      library(p.join(documents, 'Mangayomi'));
      expect(
        (await storage.getDefaultDirectory())!.path,
        p.join(documents, 'Mangayomi'),
      );
    });

    test('a library in the Documents of that folder is found', () async {
      final kept = p.join(home, 'MangatanSync-data', 'Documents', 'Mangatan');
      library(kept);
      library(p.join(documents, 'Mangayomi'));
      expect((await storage.getDefaultDirectory())!.path, kept);
    });

    test('that folder as the user folder is not nested in itself', () {
      AppFolders.debugHome = p.join(home, 'MangatanSync-data');
      expect(AppFolders.defaultData(documents), AppFolders.debugHome);
    });

    test(
      'started with that folder as the user folder, nothing moves',
      () async {
        AppFolders.debugHome = p.join(home, 'MangatanSync-data');
        documents = p.join(AppFolders.debugHome!, 'Documents');
        library(p.join(documents, 'Mangayomi'));
        expect(AppFolders.defaultData(documents), isNull);
      },
    );

    test('other platforms keep using Documents', () async {
      AppFolders.debugCanMoveData = false;
      expect(
        (await storage.getDefaultDirectory())!.path,
        p.join(documents, 'Mangatan'),
      );
    });
  });

  group('a chosen folder', () {
    test('is remembered by the next start and holds everything', () async {
      final folder = AppFolders.prepareData(p.join(temp.path, 'mine'));
      (await AppFolders.load()).setData(folder);
      AppFolders.debugReset();
      expect((await storage.getDefaultDirectory())!.path, folder);
      expect(
        (await storage.getDatabaseDirectory())!.path,
        p.join(folder, 'databases'),
      );
      // A download folder of its own still wins.
      final downloads = await storage.getDirectory(
        settings: Settings()..downloadLocation = p.join(temp.path, 'big'),
      );
      expect(downloads!.path, p.join(temp.path, 'big', 'Mangatan'));
    });

    test('that is gone stops the start, and can be given up', () async {
      final folder = AppFolders.prepareData(p.join(temp.path, 'usb'));
      final folders = await AppFolders.load();
      folders.setData(folder);
      Directory(folder).deleteSync();
      expect(folders.checkData, throwsA(isA<DataFolderMissing>()));
      await AppFolders.forgetData();
      (await AppFolders.load()).checkData();
    });

    test('a damaged file is an error, not an empty library', () async {
      File(p.join(temp.path, 'support', AppFolders.fileName))
        ..createSync(recursive: true)
        ..writeAsStringSync('{');
      await expectLater(AppFolders.load(), throwsFormatException);
      await AppFolders.forgetData();
      expect((await AppFolders.load()).data, isNull);
    });

    test('with other files in it gets a folder of its own', () {
      final picked = p.join(temp.path, 'full');
      File(p.join(picked, 'photo.jpg')).createSync(recursive: true);
      expect(AppFolders.prepareData(picked), p.join(picked, 'Mangatan'));
      library(p.join(picked, 'Mangayomi'));
      expect(AppFolders.prepareData(picked), p.join(picked, 'Mangayomi'));
    });

    test('cannot be the folder of the app', () {
      final app = p.dirname(Platform.resolvedExecutable);
      expect(
        () => AppFolders.prepareData(p.join(app, 'data-of-mine')),
        refuses(DataFolderProblem.insideApp),
      );
    });

    test('cannot be a file', () {
      final file = p.join(temp.path, 'file');
      File(file).createSync();
      expect(
        () => AppFolders.prepareData(p.join(file, 'below')),
        refuses(DataFolderProblem.notWritable),
      );
    });
  });

  test('a test build opens only libraries it started itself', () async {
    debugIsPreviewBuild = true;
    final real = p.join(temp.path, 'real');
    library(real);
    expect(
      () => AppFolders.prepareData(real),
      refuses(DataFolderProblem.otherLibrary),
    );
    final own = AppFolders.prepareData(p.join(temp.path, 'own'));
    (await AppFolders.load()).setData(own);
    library(own);
    expect(AppFolders.prepareData(own), own);
  });

  test('a new library takes over the folders chosen before it', () async {
    final folders = await AppFolders.load();
    Future<Settings> open(String name, {bool used = false}) async {
      final folder = AppFolders.prepareData(p.join(temp.path, name));
      folders.setData(
        folder,
        carry: Settings()..downloadLocation = '/chosen/downloads',
      );
      final isar = await storage.initDB(null);
      if (used) {
        await isar.writeTxn(
          () => isar.settings.put(Settings()..onboardingCompleted = true),
        );
      }
      await folders.takeCarried(isar);
      await folders.takeCarried(isar);
      final settings = isar.settings.getSync(227)!;
      await isar.close();
      return settings;
    }

    expect((await open('new')).downloadLocation, '/chosen/downloads');
    expect((await open('used', used: true)).downloadLocation, isEmpty);
  });

  test('the extension server gets a folder without other files', () {
    final picked = p.join(temp.path, 'tools');
    expect(AppFolders.prepareExtensionServer(picked), picked);
    File(p.join(picked, 'MExtensionServer-v1.0.jar')).createSync();
    expect(AppFolders.prepareExtensionServer(picked), picked);
    final full = p.join(temp.path, 'full');
    File(p.join(full, 'photo.jpg')).createSync(recursive: true);
    expect(
      AppFolders.prepareExtensionServer(full),
      p.join(full, 'extension_server'),
    );
  });
}
