import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/modules/manga/detail/widgets/read_action.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/utils/chapter_jump.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

/// The chapter Resume would open in [manga], or null while nothing has been
/// read, when the button would only point at the start.
Chapter? currentChapterFor(Manga manga, {required bool incognito}) {
  final resume = resumeChapterFor(manga, incognito: incognito);
  if (resume != null) return resume;
  final next = firstUnreadChapterFor(manga);
  if (next == null || (next.isRead ?? false)) return null;
  final page = int.tryParse(next.lastPageRead ?? '') ?? 0;
  return page > 1 || manga.chapters.any((c) => c.isRead ?? false) ? next : null;
}

/// Where to scroll for the chapter [targetId]: its place in [visible], or,
/// filtered out of it, the place of the one closest to it in [ordered] (the
/// same list, unfiltered). Null when there is nothing to show.
({int index, bool exact})? visibleChapterIndex({
  required List<Chapter> ordered,
  required List<Chapter> visible,
  required int? targetId,
}) {
  final shown = {for (var i = 0; i < visible.length; i++) visible[i].id: i};
  final exact = shown[targetId];
  if (exact != null) return (index: exact, exact: true);
  final at = ordered.indexWhere((c) => c.id == targetId);
  if (at < 0) return null;
  for (var distance = 1; distance < ordered.length; distance++) {
    for (final i in [at + distance, at - distance]) {
      if (i < 0 || i >= ordered.length) continue;
      final index = shown[ordered[i].id];
      if (index != null) return (index: index, exact: false);
    }
  }
  return null;
}

/// Beside the chapter count: scrolls the list to the current chapter.
class CurrentChapterButton extends StatelessWidget {
  const CurrentChapterButton({
    super.key,
    required this.itemType,
    required this.onPressed,
  });

  final ItemType itemType;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onPressed,
    icon: const Icon(Icons.my_location, size: 18),
    label: Text(
      itemType == ItemType.anime
          ? context.l10n.current_episode
          : context.l10n.current_chapter,
    ),
  );
}

/// Beside [CurrentChapterButton]: asks for a number and scrolls the list to
/// the chapter or episode that carries it.
class JumpToChapterButton extends StatelessWidget {
  const JumpToChapterButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onPressed,
    icon: const Icon(Icons.pin_outlined, size: 18),
    label: Text(context.l10n.jump),
  );
}

/// Asks for a chapter or episode number. Resolves to what [find] returns for
/// it, or null when cancelled; a number [find] knows nothing for is refused
/// in the dialog.
Future<Chapter?> askForChapterNumber(
  BuildContext context, {
  required ItemType itemType,
  required Chapter? Function(double number) find,
}) async {
  final l10n = context.l10n;
  final anime = itemType == ItemType.anime;
  Chapter? lookUp(String text) {
    final number = parseTypedChapterNumber(text);
    return number == null ? null : find(number);
  }

  final text = await showShioriPrompt(
    context,
    title: anime ? l10n.jump_to_episode : l10n.jump_to_chapter,
    label: anime ? l10n.episode_number : l10n.chapter_number,
    confirmLabel: l10n.jump,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    validator: (text) {
      final typed = text.trim();
      if (typed.isEmpty || lookUp(typed) != null) return null;
      return anime
          ? l10n.no_episode_with_number(typed)
          : l10n.no_chapter_with_number(typed);
    },
  );
  return text == null ? null : lookUp(text);
}
