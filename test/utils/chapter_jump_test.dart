import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/utils/chapter_jump.dart';

void main() {
  Chapter chapter(int id, String name, {double? number}) =>
      Chapter(id: id, mangaId: 1, name: name, chapterNumber: number);

  int? find(
    List<Chapter> chapters,
    double number, {
    Chapter? current,
    Set<int?> visible = const {},
  }) => findChapterByNumber(
    mangaTitle: 'Series 7',
    chapters: chapters,
    number: number,
    current: current,
    visibleIds: visible,
  )?.id;

  test('reads what is typed', () {
    expect(parseTypedChapterNumber(' 12 '), 12);
    expect(parseTypedChapterNumber('12.5'), 12.5);
    expect(parseTypedChapterNumber('12,5'), 12.5);
    expect(parseTypedChapterNumber('0'), 0);
    for (final text in ['', 'abc', '-1', '1.', '1.2.3', '1e3']) {
      expect(parseTypedChapterNumber(text), isNull, reason: text);
    }
  });

  test('finds whole and decimal numbers, and nothing for a missing one', () {
    final list = [
      chapter(1, 'Series 7 Chapter 1'),
      chapter(2, 'Vol.2 Ch.12'),
      chapter(3, 'Chapter 12.5'),
      chapter(4, 'Special'),
    ];
    expect(find(list, 12), 2);
    expect(find(list, 12.5), 3);
    expect(find(list, 7), isNull);
    expect(find(list, 0), isNull);
  });

  test('a whole number goes to its first part', () {
    final list = [chapter(1, 'Chapter 3.2'), chapter(2, 'Chapter 3.1')];
    expect(find(list, 3), 2);
    expect(find(list, 3.3), isNull);
  });

  test('the number in the name goes before the source\'s', () {
    final list = [
      chapter(1, 'Prologue', number: 1),
      chapter(2, 'Chapter 1', number: 2),
      chapter(3, 'Chapter 2', number: 3),
    ];
    expect(find(list, 1), 2);
    expect(find(list, 2), 3);
    expect(find(list, 3), 3);
  });

  test('prefers the season being watched, then a visible copy', () {
    final list = [
      chapter(1, 'Season 1 Episode 5'),
      chapter(2, 'Season 2 Episode 5'),
      chapter(3, 'Season 2 Episode 5'),
    ];
    expect(find(list, 5), 1);
    expect(find(list, 5, current: list[1]), 2);
    expect(find(list, 5, current: list[1], visible: {1, 3}), 3);
    expect(find(list, 5, visible: {3}), 3);
  });
}
