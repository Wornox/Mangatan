// The page counter in the continuous modes follows the middle of the screen,
// checked against where the pages really are on it.
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/manga/reader/image_view_vertical.dart';
import 'package:mangayomi/modules/manga/reader/image_view_webtoon.dart';
import 'package:mangayomi/services/reading_profiles.dart';
import 'package:material_ui/material_ui.dart';

import 'harness/journey.dart';
import 'harness/reader.dart';

const _pages = 8;

Future<Journey> _open(
  WidgetTester tester,
  ReaderMode mode,
  Size window, {
  int width = 60,
  int height = 90,
  void Function(int id)? onChapter,
}) async {
  final j = await Journey.start(
    tester,
    window: window,
    arrange: (seed) async {
      await seed.settings((s) => s.defaultReaderMode = mode);
      final manga = await seed.manga('Kuso Onna');
      final folder = await seed.pageFolder(
        _pages,
        width: width,
        height: height,
      );
      final chapter = Chapter(
        mangaId: manga.id,
        name: 'Chapter 1',
        chapterNumber: 1,
        archivePath: folder.path,
      )..manga.value = manga;
      await seed.db.writeTxn(() async {
        await seed.db.chapters.put(chapter);
        await chapter.manga.save();
      });
      onChapter?.call(chapter.id!);
    },
  );
  await tester.runAsync(ReadingProfile.initialize);
  await j.tapText('Kuso Onna');
  await j.openChapter('Chapter 1');
  await j.settle(rounds: 15);
  return j;
}

Finder get _strip => find.byType(ImageViewWebtoon);

ScrollController _scroll(WidgetTester tester) =>
    tester.widget<ImageViewWebtoon>(_strip).scrollController;

/// Page number at the middle of the screen, and how near its edges are.
(int, double) _pageAtMiddle(WidgetTester tester) {
  final strip = tester.widget<ImageViewWebtoon>(_strip);
  final middle = tester.getCenter(_strip);
  final horizontal = strip.scrollDirection == Axis.horizontal;
  final at = horizontal ? middle.dx : middle.dy;
  (int, double)? best;
  for (final e in find.byType(ImageViewVertical).evaluate()) {
    final box = e.renderObject! as RenderBox;
    final a = box.localToGlobal(Offset.zero);
    final b = box.localToGlobal(box.size.bottomRight(Offset.zero));
    final (start, end) = horizontal ? (a.dx, b.dx) : (a.dy, b.dy);
    if (start <= at && at < end) {
      final edge = [at - start, end - at].reduce((x, y) => x < y ? x : y);
      best = ((e.widget as ImageViewVertical).data.index! + 1, edge);
    }
  }
  return best ?? (-1, 0);
}

Future<int> _checkAlongTheStrip(Journey j, WidgetTester tester) async {
  final scroll = _scroll(tester);
  final step = scroll.position.viewportDimension * 0.13;
  var checked = 0;
  for (var at = step; at < scroll.position.maxScrollExtent - 1; at += step) {
    scroll.jumpTo(at);
    await j.settle(rounds: 2);
    final (page, edge) = _pageAtMiddle(tester);
    // On an edge, or in the gap between pages, either is right.
    if (page == -1 || edge < 12) continue;
    checked++;
    expect(
      j.pageIndicator,
      '$page / $_pages',
      reason: 'scrolled to $at of ${scroll.position.maxScrollExtent}',
    );
  }
  return checked;
}

void main() {
  const phone = Size(412, 915);
  const desktop = Size(1600, 900);

  group('the counter follows the middle of the screen', () {
    for (final (mode, window, width, height) in [
      (ReaderMode.webtoon, phone, 60, 90),
      (ReaderMode.webtoon, desktop, 60, 90),
      (ReaderMode.webtoon, phone, 90, 40),
      (ReaderMode.verticalContinuous, phone, 60, 90),
      (ReaderMode.verticalContinuous, const Size(1000, 1400), 60, 300),
      (ReaderMode.horizontalContinuous, desktop, 60, 90),
      (ReaderMode.horizontalContinuous, phone, 60, 90),
      (ReaderMode.horizontalContinuousRTL, desktop, 60, 90),
    ]) {
      testWidgets('${mode.name}, $window, pages $width x $height', (
        tester,
      ) async {
        final j = await _open(
          tester,
          mode,
          window,
          width: width,
          height: height,
        );
        expect(j.pageIndicator, '1 / $_pages');
        expect(await _checkAlongTheStrip(j, tester), greaterThan(4));
        final scroll = _scroll(tester);
        scroll.jumpTo(scroll.position.maxScrollExtent);
        await j.settle(rounds: 4);
        expect(j.pageIndicator, '$_pages / $_pages');
        scroll.jumpTo(0);
        await j.settle(rounds: 4);
        expect(j.pageIndicator, '1 / $_pages');
      });
    }

    testWidgets('zoomed in and moved, too', (tester) async {
      final j = await _open(tester, ReaderMode.webtoon, desktop);
      final scroll = _scroll(tester);
      scroll.jumpTo(3000);
      await j.settle(rounds: 4);
      // Ctrl and the wheel over the top of the screen: what is up there
      // fills it.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      final mouse = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(mouse.hover(const Offset(800, 60)));
      for (var i = 0; i < 6; i++) {
        await tester.sendEventToBinding(mouse.scroll(const Offset(0, -100)));
        await j.settle(rounds: 1);
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await j.settle(rounds: 4);
      expect(
        tester.getSize(find.byType(ImageViewVertical).first).width,
        desktop.width,
      );
      final box =
          find.byType(ImageViewVertical).evaluate().first.renderObject!
              as RenderBox;
      expect(
        box.localToGlobal(const Offset(100, 0)).dx -
            box.localToGlobal(Offset.zero).dx,
        greaterThan(250),
        reason: 'zoomed in',
      );
      expect(await _checkAlongTheStrip(j, tester), greaterThan(4));
    });
  });

  group('short pages, several on screen', () {
    for (final mode in [
      ReaderMode.horizontalContinuous,
      ReaderMode.verticalContinuous,
    ]) {
      testWidgets('${mode.name}: every press forward and back moves', (
        tester,
      ) async {
        final j = await _open(
          tester,
          mode,
          mode == ReaderMode.horizontalContinuous ? desktop : phone,
          width: mode == ReaderMode.horizontalContinuous ? 60 : 90,
          height: mode == ReaderMode.horizontalContinuous ? 90 : 40,
        );
        final scroll = _scroll(tester);
        var presses = 0;
        while (scroll.offset < scroll.position.maxScrollExtent - 1) {
          final before = scroll.offset;
          await j.key(LogicalKeyboardKey.space);
          await j.settle(rounds: 8);
          expect(scroll.offset, greaterThan(before));
          // The screen after the last page takes one, too.
          expect(++presses, lessThanOrEqualTo(_pages));
        }
        expect(j.pageIndicator, '$_pages / $_pages');
        while (scroll.offset > 1) {
          final before = scroll.offset;
          await j.key(LogicalKeyboardKey.arrowUp);
          await j.settle(rounds: 8);
          expect(scroll.offset, lessThan(before));
        }
        expect(j.pageIndicator, '1 / $_pages');
      });
    }
  });

  testWidgets('reopening shows the same place, with the same page', (
    tester,
  ) async {
    late int id;
    final j = await _open(
      tester,
      ReaderMode.webtoon,
      desktop,
      onChapter: (value) => id = value,
    );
    // Page 2 starts just above the middle: page 1 is still on screen.
    _scroll(tester).jumpTo(2400 - 450 + 60);
    await j.settle(rounds: 4);
    expect(j.pageIndicator, '2 / $_pages');
    final offset = _scroll(tester).offset;
    await j.wait(const Duration(seconds: 1));
    await j.leaveReader();
    expect(await j.savedPage(id), '2');
    await j.openChapter('Chapter 1');
    await j.wait(const Duration(seconds: 2));
    await j.settle(rounds: 15);
    expect(j.pageIndicator, '2 / $_pages');
    expect(_scroll(tester).offset, closeTo(offset, 3));
  });

  testWidgets('the last page of a chapter marks it read', (tester) async {
    late int id;
    final j = await _open(
      tester,
      ReaderMode.webtoon,
      phone,
      width: 90,
      height: 40,
      onChapter: (value) => id = value,
    );
    expect(await j.isRead(id), isNot(true));
    final scroll = _scroll(tester);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await j.settle(rounds: 4);
    await j.wait(const Duration(seconds: 1));
    expect(j.pageIndicator, '$_pages / $_pages');
    expect(await j.isRead(id), isTrue);
  });
}
