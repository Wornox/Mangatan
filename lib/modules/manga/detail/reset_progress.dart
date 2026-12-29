import 'package:mangayomi/models/changed.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/repositories/changed_part_repository.dart';
import 'package:mangayomi/repositories/chapter_repository.dart';
import 'package:mangayomi/repositories/history_repository.dart';
import 'package:mangayomi/repositories/manga_repository.dart';

/// Whether [chapter], of a manga or an anime, was finished or has a saved
/// position.
///
/// "1" is what marking a chapter as unread leaves behind, not a position.
bool hasProgress(Chapter chapter) {
  final position = chapter.lastPageRead ?? '';
  return (chapter.isRead ?? false) ||
      (position.isNotEmpty && position != '0' && position != '1');
}

/// Puts [chapters] of [manga] (a manga or an anime) back to never started:
/// unread, no position.
///
/// The title has one history row, naming the chapter opened last. If that is
/// one of [chapters], it goes back to the nearest earlier chapter in [inOrder]
/// (all chapters, first to last) that has progress, else the nearest later
/// one. With none left the row is removed, so nothing offers to resume.
Future<void> resetProgress(
  Manga manga,
  Iterable<Chapter> chapters, {
  required List<Chapter> inOrder,
}) {
  final ids = {for (final c in chapters) c.id!};
  final order = [for (final c in inOrder) c.id!];
  // The manga reader takes an empty position as unknown and looks up its own
  // older record of the page instead; "1" is the first page.
  final notStarted = manga.itemType == ItemType.manga ? '1' : '';
  return chapterRepository.writeTransaction(() {
    final now = DateTime.now().millisecondsSinceEpoch;
    // Read again: the reader, the player or a sync may have written since the
    // list was drawn.
    final rows = chapterRepository.getAllByIds(ids.toList()).nonNulls.toList();
    for (final row in rows) {
      row
        ..isRead = false
        ..lastPageRead = notStarted
        ..updatedAt = now;
    }
    chapterRepository.putAllSync(rows);

    final started = {
      for (final row in chapterRepository.getAllByIds(order).nonNulls)
        if (hasProgress(row)) row.id!: row,
    };
    for (final history in historyRepository.getAllByMangaId(manga.id)) {
      if (!ids.contains(history.chapterId)) continue;
      final at = order.indexOf(history.chapterId!);
      final target = at < 0
          ? null
          : order
                    .take(at)
                    .toList()
                    .reversed
                    .map((id) => started[id])
                    .nonNulls
                    .firstOrNull ??
                order
                    .skip(at + 1)
                    .map((id) => started[id])
                    .nonNulls
                    .firstOrNull;
      if (target != null) {
        historyRepository.putSync(
          history
            ..chapterId = target.id
            ..chapter.value = target
            ..updatedAt = now,
        );
        continue;
      }
      historyRepository.deleteSync(history.id!);
      changedPartRepository.recordIfSyncOn(
        ActionType.removeHistory,
        history.id,
        '{}',
        false,
        clientId: history.clientId,
      );
    }

    // Written unchanged so the library counts its unread chapters again.
    final stored = mangaRepository.findById(manga.id!);
    if (stored != null) mangaRepository.putSync(stored);
  });
}
