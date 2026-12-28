import 'package:mangayomi/models/changed.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/repositories/changed_part_repository.dart';
import 'package:mangayomi/repositories/chapter_repository.dart';
import 'package:mangayomi/repositories/history_repository.dart';
import 'package:mangayomi/repositories/manga_repository.dart';

/// Whether [episode] was seen or has a saved position.
///
/// "1" is what marking an episode as unseen leaves behind, not a position.
bool hasEpisodeProgress(Chapter episode) {
  final position = episode.lastPageRead ?? '';
  return (episode.isRead ?? false) ||
      (position.isNotEmpty && position != '0' && position != '1');
}

/// Puts [episodes] of [anime] back to never started: unseen, no position.
///
/// The anime has one history row, naming the episode opened last. If that is
/// one of [episodes], it goes back to the nearest earlier episode in [inOrder]
/// (all episodes, first to last) that has progress, else the nearest later
/// one. With none left the row is removed, so nothing offers to resume.
Future<void> resetEpisodeProgress(
  Manga anime,
  Iterable<Chapter> episodes, {
  required List<Chapter> inOrder,
}) {
  final ids = {for (final e in episodes) e.id!};
  final order = [for (final e in inOrder) e.id!];
  return chapterRepository.writeTransaction(() {
    final now = DateTime.now().millisecondsSinceEpoch;
    // Read again: playback or a sync may have written since the list was drawn.
    final rows = chapterRepository.getAllByIds(ids.toList()).nonNulls.toList();
    for (final row in rows) {
      row
        ..isRead = false
        ..lastPageRead = ''
        ..updatedAt = now;
    }
    chapterRepository.putAllSync(rows);

    final started = {
      for (final row in chapterRepository.getAllByIds(order).nonNulls)
        if (hasEpisodeProgress(row)) row.id!: row,
    };
    for (final history in historyRepository.getAllByMangaId(anime.id)) {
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

    // Written unchanged so the library counts its unseen episodes again.
    final storedAnime = mangaRepository.findById(anime.id!);
    if (storedAnime != null) mangaRepository.putSync(storedAnime);
  });
}
