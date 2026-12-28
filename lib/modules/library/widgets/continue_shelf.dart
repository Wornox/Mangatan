import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/modules/history/providers/isar_providers.dart';
import 'package:mangayomi/modules/library/widgets/library_entry_utils.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/repositories/chapter_repository.dart';
import 'package:mangayomi/repositories/manga_repository.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:mangayomi/services/reading_profiles.dart';
import 'package:mangayomi/utils/extensions/chapter_extensions.dart';
import 'package:shiori/shiori.dart';

/// Whether libraries open on the "Continue" row.
class ContinueShelfState extends Notifier<bool> {
  @override
  bool build() => settingsRepository.current.showContinueShelf ?? true;

  void set(bool value) {
    state = value;
    settingsRepository.update((s) => s.showContinueShelf = value);
  }
}

final continueShelfProvider = NotifierProvider<ContinueShelfState, bool>(
  ContinueShelfState.new,
);

/// A series to pick up again: where the reader stopped, and how far through
/// that chapter or episode they were.
class ContinueEntry {
  const ContinueEntry({
    required this.manga,
    required this.chapter,
    required this.progress,
  });

  final Manga manga;
  final Chapter chapter;

  /// How far through [chapter] the reader is, 0 to 1. 0 when not known.
  final double progress;
}

/// How long a chapter is, in the unit its saved position counts in: pages for
/// manga, milliseconds for anime. Novels save a fraction, so theirs is 1.
/// 0 when it is not known, as for an episode never opened on this version.
num chapterLength(Manga manga, Chapter chapter) => switch (manga.itemType) {
  ItemType.manga => ReadingProfile.series(
    'manga',
    manga.id,
  ).get('pages.${chapter.id}', 0),
  ItemType.anime => int.tryParse(chapter.duration ?? '') ?? 0,
  ItemType.novel => 1,
};

/// How far through [chapter] its saved position is, 0 to 1. Returns 0 when
/// that cannot be told, so that no bar is drawn rather than a wrong one.
double chapterProgress(Chapter chapter, num length) {
  if (chapter.isRead ?? false) return 1;
  final saved = chapter.lastPageRead ?? '';
  // '1' is also what every media type stores for "not started".
  if (saved == '1') return 0;
  final position = double.tryParse(saved) ?? 0;
  // A position past the end means the two are not in the same unit, such as
  // a source that gives the running time in seconds.
  if (!(position > 0 && length > 0 && position <= length)) return 0;
  return position / length;
}

/// The series to offer under "Continue": the most recently read first, each
/// once, only those still in the library, at most [limit].
///
/// [chapterById] and [mangaById] are resolved in one batch by the caller,
/// so building the shelf costs two reads rather than two per row.
List<ContinueEntry> continueEntries(
  List<History> history, {
  required Map<int, Chapter> chapterById,
  required Map<int, Manga> mangaById,
  int limit = 12,
  num Function(Manga, Chapter) lengthOf = chapterLength,
}) {
  int when(History h) => int.tryParse(h.date ?? '') ?? 0;
  final sorted = [...history]..sort((a, b) => when(b).compareTo(when(a)));
  final seen = <int>{};
  final out = <ContinueEntry>[];
  for (final h in sorted) {
    final chapter = chapterById[h.chapterId];
    final manga = mangaById[chapter?.mangaId ?? h.mangaId];
    if (chapter == null || manga == null || manga.id == null) continue;
    if (!(manga.favorite ?? false) || !seen.add(manga.id!)) continue;
    out.add(
      ContinueEntry(
        manga: manga,
        chapter: chapter,
        progress: chapterProgress(chapter, lengthOf(manga, chapter)),
      ),
    );
    if (out.length == limit) break;
  }
  return out;
}

/// "Continue" at the top of a library: the series in progress for this
/// media, one tap from the reader. Renders nothing when there is none.
class ContinueShelf extends ConsumerWidget {
  const ContinueShelf({super.key, required this.itemType});

  final ItemType itemType;

  static const double _coverWidth = 96;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(continueShelfProvider)) return const SizedBox.shrink();
    final history = ref.watch(getAllHistoryStreamProvider(itemType: itemType));
    final entries = history.whenOrNull(
      data: (rows) {
        final chapterIds = rows.map((h) => h.chapterId).nonNulls.toList();
        final chapterById = {
          for (final c in chapterRepository.getAllByIds(chapterIds).nonNulls)
            c.id!: c,
        };
        final mangaIds = chapterById.values
            .map((c) => c.mangaId)
            .nonNulls
            .toSet()
            .toList();
        final mangaById = {
          for (final m in mangaRepository.getAllByIds(mangaIds).nonNulls)
            m.id!: m,
        };
        return continueEntries(
          rows,
          chapterById: chapterById,
          mangaById: mangaById,
        );
      },
    );
    if (entries == null || entries.isEmpty) return const SizedBox.shrink();

    // The tile measures itself with the same fonts and line struts it draws
    // with, so CJK titles cannot outgrow the row.
    final tileHeight = ShioriCoverTile.maxHeight(context, width: _coverWidth);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShioriSectionHeader(
          title: context.l10n.continue_reading,
          overline: true,
        ),
        SizedBox(
          height: tileHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: ShioriSpace.s16),
            itemCount: entries.length,
            separatorBuilder: (_, _) => const SizedBox(width: ShioriSpace.s12),
            itemBuilder: (context, i) {
              final e = entries[i];
              return SizedBox(
                width: _coverWidth,
                child: ShioriCoverTile(
                  subtitle: e.chapter.name,
                  cover: ShioriCover(
                    image: resolveCoverImage(e.manga, ref),
                    title: e.manga.name ?? '',
                    progress: e.progress,
                    onTap: () => e.chapter.pushToReaderView(context),
                    onLongPress: () =>
                        context.push('/manga-reader/detail', extra: e.manga.id),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: ShioriSpace.s8),
      ],
    );
  }
}
