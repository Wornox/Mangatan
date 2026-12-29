import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/changed.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/sync_preference.dart';
import 'package:mangayomi/modules/manga/detail/reset_progress.dart';
import 'package:mangayomi/modules/manga/detail/widgets/read_action.dart';
import 'package:mangayomi/providers/storage_provider.dart';

void main() {
  late Directory dir;
  late Isar db;

  setUpAll(() async {
    await Isar.initializeIsarCore(download: true);
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mangayomi-reset-progress-');
    db = await StorageProvider().initDB(dir.path);
    app.isar = db;
  });

  tearDown(() async {
    await db.close(deleteFromDisk: true);
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  /// Four episodes. [seen] are marked seen, [positions] hold a position, both
  /// by number; history names the episode [last].
  Future<(Manga, List<Chapter>)> anime({
    ItemType type = ItemType.anime,
    Set<int> seen = const {},
    Map<int, String> positions = const {},
    required int last,
  }) async {
    final manga = Manga(
      source: 'Demo',
      author: '',
      artist: '',
      genre: const [],
      imageUrl: null,
      lang: 'en',
      link: '/anime',
      name: 'Anime',
      status: Status.ongoing,
      description: '',
      sourceId: null,
      itemType: type,
    );
    final episodes = <Chapter>[];
    await db.writeTxn(() async {
      await db.mangas.put(manga);
      for (var i = 1; i <= 4; i++) {
        final episode = Chapter(
          mangaId: manga.id,
          name: 'Episode $i',
          isRead: seen.contains(i),
          isBookmarked: true,
          lastPageRead: positions[i] ?? '',
          duration: '1440000',
        )..manga.value = manga;
        await db.chapters.put(episode);
        await episode.manga.save();
        episodes.add(episode);
      }
      final history = History(
        clientId: 77,
        itemType: type,
        chapterId: episodes[last - 1].id,
        mangaId: manga.id,
        date: '5',
        readingTimeSeconds: 900,
      )..chapter.value = episodes[last - 1];
      await db.historys.put(history);
      await history.chapter.save();
    });
    return ((await db.mangas.get(manga.id!))!, episodes);
  }

  test('only a seen mark or a real position counts as progress', () {
    Chapter episode(String? position, {bool seen = false}) => Chapter(
      mangaId: 1,
      name: 'Episode',
      isRead: seen,
      lastPageRead: position,
    );
    expect(hasProgress(episode('28000')), isTrue);
    expect(hasProgress(episode('', seen: true)), isTrue);
    for (final none in [null, '', '0', '1']) {
      expect(hasProgress(episode(none)), isFalse, reason: '$none');
    }
  });

  test('clears seen and position, keeps the rest', () async {
    final (manga, episodes) = await anime(
      seen: {1, 2},
      positions: {3: '28000'},
      last: 3,
    );
    await resetProgress(manga, [episodes[1], episodes[2]], inOrder: episodes);

    final rows = db.chapters.getAllSync([for (final e in episodes) e.id!]);
    expect([for (final r in rows) r!.isRead], [true, false, false, false]);
    expect(rows[2]!.lastPageRead, '');
    expect(rows[2]!.updatedAt, greaterThan(0));
    expect(rows[2]!.isBookmarked, isTrue);
    expect(rows[2]!.duration, '1440000');
    expect(rows[2]!.manga.value?.id, manga.id);
    expect(rows[0]!.updatedAt, 0);
  });

  test('a manga chapter goes back to its first page', () async {
    final (manga, chapters) = await anime(
      type: ItemType.manga,
      seen: {1, 2},
      positions: {3: '12'},
      last: 3,
    );
    await resetProgress(manga, [chapters[1], chapters[2]], inOrder: chapters);

    final rows = db.chapters.getAllSync([for (final c in chapters) c.id!]);
    expect([for (final r in rows) r!.isRead], [true, false, false, false]);
    // Not empty: the reader would then look up its older record of the page.
    expect([for (final r in rows.sublist(1, 3)) r!.lastPageRead], ['1', '1']);
    expect(
      [for (final r in rows) hasProgress(r!)],
      [true, false, false, false],
    );
    expect(rows[2]!.updatedAt, greaterThan(0));
    expect(rows[2]!.isBookmarked, isTrue);
    expect(rows[3]!.updatedAt, 0);
    expect(resumeChapterFor(manga, incognito: false)?.name, 'Episode 1');
  });

  test('resume goes back to the nearest earlier watched episode', () async {
    final (manga, episodes) = await anime(
      seen: {1, 2},
      positions: {4: '28000'},
      last: 4,
    );
    await resetProgress(manga, [episodes[3]], inOrder: episodes);

    expect(resumeChapterFor(manga, incognito: false)?.name, 'Episode 2');
    final history = db.historys.where().findAllSync().single;
    expect(history.chapterId, episodes[1].id);
    expect(history.readingTimeSeconds, 900);
    expect(history.updatedAt, greaterThan(0));
  });

  test('else to the nearest later one', () async {
    final (manga, episodes) = await anime(
      positions: {1: '28000', 3: '5000'},
      last: 1,
    );
    await resetProgress(manga, [episodes[0]], inOrder: episodes);
    expect(resumeChapterFor(manga, incognito: false)?.name, 'Episode 3');
  });

  test('another episode opened last stays the one to resume', () async {
    final (manga, episodes) = await anime(
      seen: {1},
      positions: {2: '28000'},
      last: 2,
    );
    await resetProgress(manga, [episodes[0]], inOrder: episodes);
    expect(resumeChapterFor(manga, incognito: false)?.name, 'Episode 2');
    expect(db.historys.where().findAllSync().single.updatedAt, 0);
  });

  test(
    'the only started episode leaves no history, and sync hears of it',
    () async {
      await db.writeTxn(
        () => db.syncPreferences.put(SyncPreference(syncId: 1, syncOn: true)),
      );
      final (manga, episodes) = await anime(positions: {1: '28000'}, last: 1);
      await resetProgress(manga, [episodes[0]], inOrder: episodes);

      expect(db.historys.countSync(), 0);
      expect(resumeChapterFor(manga, incognito: false), isNull);
      final change = db.changedParts.where().findAllSync().single;
      expect(change.actionType, ActionType.removeHistory);
      expect(change.clientId, 77);
    },
  );
}
