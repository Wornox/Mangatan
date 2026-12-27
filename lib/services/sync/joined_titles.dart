// Native sync once gave two copies of a title one clientId when their sources
// shared a name, as the languages of a source do. Sync tells rows apart by
// that id alone, so removing one copy from the library removed both.
import 'dart:math';

import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/models/update.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi_sync/mangayomi_sync.dart';

/// Whether [a] and [b] are one title of one source.
bool isSameTitle(Manga a, Manga b) =>
    a.itemType == b.itemType &&
    (a.link ?? '') == (b.link ?? '') &&
    isSameSource(
      sourceId: a.sourceId,
      source: a.source,
      otherSourceId: b.sourceId,
      otherSource: b.source,
    );

/// Gives every title that shares its clientId with a different one an id of
/// its own. The first keeps the id, and all are dated now, with what belongs
/// to the others, so that the next upload tells the host which is which.
Future<void> separateJoinedTitles(int Function() generateId) =>
    dbWriteQueue.run(() {
      final seen = <int>{};
      final shared = <int>{
        for (final id
            in isar.mangas
                .filter()
                .clientIdIsNotNull()
                .clientIdProperty()
                .findAllSync()
                .nonNulls)
          if (!seen.add(id)) id,
      };
      if (shared.isEmpty) return;

      isar.writeTxnSync(() {
        final now = DateTime.now().millisecondsSinceEpoch;
        int later(int? updatedAt) => max(now, (updatedAt ?? 0) + 1);

        for (final clientId in shared) {
          final rows = isar.mangas
              .where()
              .clientIdEqualTo(clientId)
              .findAllSync();
          final titles = [rows.first];
          for (final row in rows.skip(1)) {
            final known = titles
                .where((title) => isSameTitle(title, row))
                .firstOrNull;
            if (known == null) titles.add(row);
            final newId = known?.clientId ?? generateId();
            if (newId == clientId) continue;
            isar.mangas.putSync(
              row
                ..clientId = newId
                ..updatedAt = later(row.updatedAt),
            );
            _moveChildren(row.id!, generateId, later);
          }
          if (titles.length > 1) {
            isar.mangas.putSync(
              titles.first..updatedAt = later(titles.first.updatedAt),
            );
          }
        }
      });
    });

/// Dates what belongs to the title [mangaId], so that it is uploaded under
/// the title's new id. Chapters joined along with the titles part too.
void _moveChildren(
  int mangaId,
  int Function() generateId,
  int Function(int? updatedAt) later,
) {
  final chapters = isar.chapters
      .where()
      .mangaIdEqualToAnyIsRead(mangaId)
      .findAllSync();
  for (final chapter in chapters) {
    final clientId = chapter.clientId;
    if (clientId != null &&
        isar.chapters.where().clientIdEqualTo(clientId).countSync() > 1) {
      chapter.clientId = generateId();
    }
    isar.chapters.putSync(chapter..updatedAt = later(chapter.updatedAt));
  }
  for (final row
      in isar.tracks.where().mangaIdEqualToAnyItemType(mangaId).findAllSync()) {
    isar.tracks.putSync(row..updatedAt = later(row.updatedAt));
  }
  for (final row
      in isar.historys.where().mangaIdEqualTo(mangaId).findAllSync()) {
    isar.historys.putSync(row..updatedAt = later(row.updatedAt));
  }
  for (final row
      in isar.updates.where().mangaIdEqualTo(mangaId).findAllSync()) {
    isar.updates.putSync(row..updatedAt = later(row.updatedAt));
  }
}
