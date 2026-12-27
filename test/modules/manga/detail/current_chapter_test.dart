import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/modules/manga/detail/manga_detail_main.dart';
import 'package:mangayomi/modules/manga/detail/widgets/current_chapter.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/perf/perf_metrics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

import '../../../test_utils/isar_library.dart';

const _count = 220;
const _current = 90;

void main() {
  late Directory dir;
  late Isar db;
  late Manga series;
  late Manga untouched;
  final ids = <int, int>{};

  Manga manga(String name) => Manga(
    source: 'Demo',
    author: '',
    artist: '',
    genre: const ['Drama'],
    imageUrl: null,
    lang: 'en',
    link: '/$name',
    name: name,
    status: Status.ongoing,
    description: 'A description.\n' * 6,
    sourceId: null,
    favorite: true,
  );

  setUpAll(() async {
    PerfMetrics.enabled = false;
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
    dir = await Directory.systemTemp.createTemp('mangayomi-current-');
    db = await StorageProvider().initDB(dir.path);
    app.isar = db;
    series = manga('Long');
    untouched = manga('New');
    await db.writeTxn(() async {
      await db.settings.put(await db.settings.get(227) ?? Settings());
      for (final entry in [series, untouched]) {
        await db.mangas.put(entry);
        for (var i = 1; i <= _count; i++) {
          final chapter = Chapter(
            mangaId: entry.id,
            // Rows of differing heights.
            name: i % 7 == 0
                ? 'Chapter $i: ${'a rather long title ' * 4}'
                : 'Chapter $i',
            isRead: entry == series && i < _current,
            lastPageRead: entry == series && i == _current ? '8' : '',
          );
          await db.chapters.put(chapter);
          chapter.manga.value = entry;
          await chapter.manga.save();
          if (entry == series) ids[i] = chapter.id!;
        }
      }
      final history = History(
        mangaId: series.id,
        date: '1',
        itemType: ItemType.manga,
        chapterId: ids[_current],
      )..chapter.value = await db.chapters.get(ids[_current]!);
      await db.historys.put(history);
      await history.chapter.save();
    });
  });

  tearDownAll(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> open(WidgetTester tester, Manga entry, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildShioriTheme(
            brightness: Brightness.dark,
            colors: FlexColor.schemesList[2].dark,
            tintSurfaces: false,
            blendLevel: 10,
            density: ShioriDensity.phone,
          ),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MangaReaderDetail(mangaId: entry.id!),
        ),
      ),
    );
    await settle(tester);
  }

  // Ascending is the default; descending is the same list picked reversed.
  Future<void> sort(WidgetTester tester, {required bool ascending}) =>
      tester.runAsync(
        () => db.writeTxn(() async {
          final settings = (await db.settings.get(227))!;
          settings.sortChapterList = [
            SortChapter(mangaId: series.id, reverse: ascending, chosen: true),
          ];
          await db.settings.put(settings);
        }),
      );

  for (final (name, size) in [
    ('narrow', const Size(400, 800)),
    ('wide', const Size(1400, 900)),
  ]) {
    for (final ascending in [true, false]) {
      testWidgets('$name, ${ascending ? 'ascending' : 'descending'}: '
          'brings the current chapter to the middle', (tester) async {
        await sort(tester, ascending: ascending);
        await open(tester, series, size);
        final row = find.byKey(ValueKey('chapter_swipe_${ids[_current]}'));
        expect(row, findsNothing);

        await tester.tap(find.text('Current chapter'));
        await settle(tester);

        expect(tester.takeException(), isNull);
        expect(row, findsOneWidget);
        expect(tester.getCenter(row).dy, closeTo(size.height / 2, 90));
        // The highlight goes away.
        await tester.pump(const Duration(seconds: 3));
      });
    }
  }

  for (final (name, size) in [
    ('narrow', const Size(400, 800)),
    ('wide', const Size(1400, 900)),
  ]) {
    testWidgets('$name: Jump goes to the number typed', (tester) async {
      await sort(tester, ascending: true);
      await open(tester, series, size);
      final row = find.byKey(ValueKey('chapter_swipe_${ids[150]}'));
      expect(row, findsNothing);

      await tester.tap(find.text('Jump'));
      await settle(tester);
      expect(find.text('Jump to chapter'), findsOneWidget);
      // A number the series does not have is refused, and the dialog stays.
      await tester.enterText(find.byType(TextField).last, '999');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(find.text('There is no chapter 999'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, '150');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('Jump to chapter'), findsNothing);
      expect(row, findsOneWidget);
      expect(tester.getCenter(row).dy, closeTo(size.height / 2, 90));
      await tester.pump(const Duration(seconds: 3));
    });
  }

  testWidgets('no button before anything is read', (tester) async {
    await open(tester, untouched, const Size(400, 800));
    expect(find.textContaining('220 chapters'), findsOneWidget);
    expect(find.text('Current chapter'), findsNothing);
    // Jumping needs no progress.
    expect(find.text('Jump'), findsOneWidget);
  });

  test('filtered out, the nearest visible chapter stands in', () {
    final all = [for (var i = 1; i <= 6; i++) Chapter(id: i, mangaId: 1, name: '$i')];
    ({int index, bool exact})? find(List<int> visible, int target) =>
        visibleChapterIndex(
          ordered: all,
          visible: [for (final id in visible) all[id - 1]],
          targetId: target,
        );

    expect(find([1, 3, 6], 3), (index: 1, exact: true));
    expect(find([1, 5, 6], 3), (index: 1, exact: false));
    expect(find([1, 2], 6), (index: 1, exact: false));
    expect(find([], 3), isNull);
  });
}
