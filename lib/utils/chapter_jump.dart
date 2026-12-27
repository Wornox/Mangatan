import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/utils/chapter_recognition.dart';

/// The chapter number typed as [text] ("12", "12.5" or "12,5"), or null when
/// it is not one.
double? parseTypedChapterNumber(String text) {
  final typed = text.trim().replaceAll(',', '.');
  return RegExp(r'^\d+(\.\d+)?$').hasMatch(typed)
      ? double.tryParse(typed)
      : null;
}

/// The chapter of [chapters] numbered [number], or null when there is none.
///
/// The number in a chapter's name, which is the one the reader sees, goes
/// before the number its source gives, which may count differently. A whole
/// number with no chapter of its own finds the first of its parts (12.1 for
/// 12).
///
/// When several chapters carry the number (seasons that start over,
/// scanlator copies), one in the season of [current] is preferred, then one
/// among [visibleIds], then the first.
Chapter? findChapterByNumber({
  required String mangaTitle,
  required Iterable<Chapter> chapters,
  required double number,
  Chapter? current,
  Set<int?> visibleIds = const {},
}) {
  final recognition = ChapterRecognition();
  (int, double?) named(Chapter c) =>
      recognition.rawSeasonAndNumber(mangaTitle, c.name ?? '');
  bool same(double? a) => a != null && (a - number).abs() < 0.0001;

  final all = chapters.toList();
  var matches = [
    for (final c in all)
      if (same(named(c).$2)) c,
  ];
  if (matches.isEmpty) {
    matches = [
      for (final c in all)
        if (same(normalizeSourceChapterNumber(c.chapterNumber))) c,
    ];
  }
  if (matches.isEmpty && number == number.truncateToDouble()) {
    final parts = [
      for (final c in all)
        if (named(c).$2 case final n? when n.floor() == number) (c, n),
    ];
    if (parts.isEmpty) return null;
    final first = parts.map((p) => p.$2).reduce((a, b) => a < b ? a : b);
    matches = [
      for (final (c, n) in parts)
        if (n == first) c,
    ];
  }
  if (matches.isEmpty) return null;

  final season = current == null ? null : named(current).$1;
  int rank(Chapter c) =>
      (named(c).$1 == season ? 2 : 0) + (visibleIds.contains(c.id) ? 1 : 0);
  return matches.reduce((best, c) => rank(c) > rank(best) ? c : best);
}
