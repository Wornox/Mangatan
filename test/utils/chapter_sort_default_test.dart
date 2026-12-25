import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/modules/manga/detail/previous_chapters.dart';

void main() {
  test('a sort nobody picked lists the first chapter at the top', () {
    expect(SortChapter(mangaId: 1).listsAscending, isTrue);
    // Saved by opening the title with an earlier version.
    final opened = SortChapter.fromJson({
      'mangaId': 1,
      'index': 1,
      'reverse': false,
    });
    expect(opened.listsAscending, isTrue);
  });

  test('a picked sort stays as it is', () {
    expect(SortChapter(chosen: true).listsAscending, isFalse);
    expect(SortChapter(chosen: true, reverse: true).listsAscending, isTrue);
    // Another index is only reached by picking it.
    expect(SortChapter(index: 2).listsAscending, isFalse);
    expect(SortChapter(index: 3, reverse: true).listsAscending, isTrue);
  });

  test('a picked sort survives a backup', () {
    final restored = SortChapter.fromJson(SortChapter(chosen: true).toJson());
    expect(restored.chosen, isTrue);
    expect(restored.listsAscending, isFalse);
  });

  test('previous chapters are the earlier ones in either direction', () {
    final chapters = [
      for (var i = 1; i <= 4; i++) Chapter(id: i, mangaId: 1, name: '$i'),
    ];
    List<String?> names(List<Chapter> list) => [for (final c in list) c.name];

    expect(names(previousChapters(chapters, chapters[2], ascending: true)), [
      '2',
      '1',
    ]);
    final descending = chapters.reversed.toList();
    expect(names(previousChapters(descending, chapters[2], ascending: false)), [
      '2',
      '1',
    ]);
    expect(previousChapters(chapters, chapters[0], ascending: true), isEmpty);
  });
}
