import 'package:mangayomi/models/chapter.dart';

/// The chapters before [chapter] in a list shown [ascending] (first chapter
/// at the top) or descending, the nearest one first.
List<Chapter> previousChapters(
  List<Chapter> shown,
  Chapter chapter, {
  required bool ascending,
}) {
  final index = shown.indexOf(chapter);
  if (index < 0) return const [];
  return ascending
      ? shown.sublist(0, index).reversed.toList()
      : shown.sublist(index + 1);
}
