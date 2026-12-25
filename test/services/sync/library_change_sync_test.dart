import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/sync/library_change_sync.dart';

import '../../test_utils/isar_library.dart';

const _delay = Duration(milliseconds: 100);

void main() {
  late Directory directory;
  late Isar database;
  late LibraryChangeSync changes;
  late int syncs;
  late bool enabled;
  late bool busy;

  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  Manga manga(int id, {bool favorite = false}) => Manga(
    id: id,
    source: 'Source',
    author: null,
    artist: null,
    genre: [],
    imageUrl: null,
    lang: 'en',
    link: '/title$id',
    name: 'Title $id',
    status: Status.ongoing,
    description: null,
    sourceId: 1,
  )..favorite = favorite;

  Chapter chapter(int id, {bool read = false}) =>
      Chapter(id: id, mangaId: 1, name: 'Chapter $id', isRead: read);

  Future<void> write(void Function() body) async => database.writeTxnSync(body);

  /// Long enough for the watch, the delay and the look at the database.
  Future<void> settle() => Future<void>.delayed(_delay * 5);

  setUp(() async {
    directory = Directory.systemTemp.createTempSync('library_change_sync');
    database = await Isar.open(
      appIsarSchemas,
      directory: directory.path,
      name: 'library_change_sync_${directory.path.hashCode}',
    );
    await write(() {
      database.mangas.putSync(manga(1, favorite: true));
      database.mangas.putSync(manga(2));
      database.chapters.putAllSync([chapter(1), chapter(2), chapter(3)]);
    });
    syncs = 0;
    enabled = true;
    busy = false;
    changes = LibraryChangeSync(
      enabled: () => enabled,
      busy: () => busy,
      sync: () async => syncs++,
      delay: _delay,
    );
    await changes.start(database);
  });

  tearDown(() async {
    changes.stop();
    await database.close(deleteFromDisk: true);
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });

  test('a finished chapter syncs once', () async {
    await write(() => database.chapters.putSync(chapter(1, read: true)));
    await settle();
    expect(syncs, 1);
  });

  test('a burst of changes makes one sync', () async {
    for (var id = 1; id <= 3; id++) {
      await write(() => database.chapters.putSync(chapter(id, read: true)));
    }
    await settle();
    expect(syncs, 1);
  });

  test('adding to and removing from the library sync', () async {
    await write(() => database.mangas.putSync(manga(2, favorite: true)));
    await settle();
    expect(syncs, 1);

    await write(() => database.mangas.putSync(manga(2)));
    await settle();
    expect(syncs, 2);
  });

  test('a page turn or a refresh syncs nothing', () async {
    await write(() {
      database.chapters.putSync(chapter(1)..lastPageRead = '5');
      database.mangas.putSync(manga(1, favorite: true)..name = 'Renamed');
      database.chapters.putSync(chapter(4));
    });
    await settle();
    expect(syncs, 0);
  });

  test('a change during a sync is followed by one more', () async {
    busy = true;
    await write(() => database.chapters.putSync(chapter(1, read: true)));
    await settle();
    await write(() => database.chapters.putSync(chapter(2, read: true)));
    await settle();
    expect(syncs, 0);

    busy = false;
    await settle();
    expect(syncs, 1);
  });

  test('nothing syncs while syncing is off, nor later for it', () async {
    enabled = false;
    await write(() => database.chapters.putSync(chapter(1, read: true)));
    await settle();
    enabled = true;
    await write(() => database.chapters.putSync(chapter(1, read: true)));
    await settle();
    expect(syncs, 0);
  });

  test('what a sync wrote itself is not sent back', () async {
    await write(() {
      database.chapters.putSync(chapter(1, read: true));
      database.mangas.deleteSync(1);
    });
    changes.absorb(
      AppliedLibraryRows()
        ..read[1] = true
        ..inLibrary[1] = false,
    );
    await settle();
    expect(syncs, 0);
  });
}
