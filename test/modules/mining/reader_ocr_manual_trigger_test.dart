import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/modules/manga/reader/u_chap_data_preload.dart';
import 'package:mangayomi/modules/mining/widgets/reader_ocr_overlay.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('readerOcrShouldAutoScan', () {
    test('automatic trigger auto-scans without an explicit request', () {
      expect(
        readerOcrShouldAutoScan(
          trigger: OcrScanTrigger.automatic,
          manualRequest: false,
        ),
        isTrue,
      );
    });

    test('manual trigger does not auto-scan on chapter open', () {
      expect(
        readerOcrShouldAutoScan(
          trigger: OcrScanTrigger.manual,
          manualRequest: false,
        ),
        isFalse,
      );
    });

    test('manual trigger scans when the user explicitly requests it', () {
      expect(
        readerOcrShouldAutoScan(
          trigger: OcrScanTrigger.manual,
          manualRequest: true,
        ),
        isTrue,
      );
    });

    test('automatic trigger still scans for an explicit request', () {
      expect(
        readerOcrShouldAutoScan(
          trigger: OcrScanTrigger.automatic,
          manualRequest: true,
        ),
        isTrue,
      );
    });
  });

  group('readerOcrCurrentScanPage', () {
    UChapDataPreload page(int index, {bool isTransitionPage = false}) =>
        UChapDataPreload(
          null,
          null,
          null,
          !isTransitionPage,
          null,
          index,
          null,
          index,
          isTransitionPage: isTransitionPage,
          localArtifactPath: 'current-page/page-$index.avif',
        );

    test('returns the page at the current start index only', () {
      final pages = [page(0), page(1), page(2)];
      expect(
        readerOcrCurrentScanPage(pages, startIndex: 1)?.pageIndex,
        1,
        reason: 'a manual scan must target the current page, not the chapter',
      );
    });

    test('defaults to the first page when no index is given', () {
      final pages = [page(5), page(6)];
      expect(readerOcrCurrentScanPage(pages)?.pageIndex, 5);
    });

    test('clamps an out-of-range index to the last page', () {
      final pages = [page(0), page(1)];
      expect(readerOcrCurrentScanPage(pages, startIndex: 99)?.pageIndex, 1);
    });

    test('skips a transition current page to the next real page', () {
      final pages = [page(0), page(1, isTransitionPage: true), page(2)];
      expect(readerOcrCurrentScanPage(pages, startIndex: 1)?.pageIndex, 2);
    });

    test('returns null when every page is a transition page', () {
      final pages = [
        page(0, isTransitionPage: true),
        page(1, isTransitionPage: true),
      ];
      expect(readerOcrCurrentScanPage(pages, startIndex: 0), isNull);
    });

    test('returns null for an empty page list', () {
      expect(readerOcrCurrentScanPage(const [], startIndex: 0), isNull);
    });
  });

  group('OcrScanTrigger preference', () {
    late Directory tempDirectory;

    setUpAll(() async {
      tempDirectory = await Directory.systemTemp.createTemp(
        'mangatan-ocr-trigger-preferences-',
      );
      Hive.init(tempDirectory.path);
    });

    setUp(() async {
      if (Hive.isBoxOpen('mining_preferences')) {
        await Hive.box<dynamic>('mining_preferences').close();
      }
      await Hive.deleteBoxFromDisk('mining_preferences');
    });

    tearDownAll(() async {
      await Hive.close();
      if (await tempDirectory.exists()) {
        await tempDirectory.delete(recursive: true);
      }
    });

    test('defaults to automatic to preserve existing behavior', () async {
      expect(
        await MiningPreferences.getOcrScanTrigger(),
        OcrScanTrigger.automatic,
      );
    });

    test('persists the manual trigger across box reopen', () async {
      await MiningPreferences.setOcrScanTrigger(OcrScanTrigger.manual);
      await Hive.box<dynamic>('mining_preferences').close();

      expect(
        await MiningPreferences.getOcrScanTrigger(),
        OcrScanTrigger.manual,
      );
    });

    test('falls back to automatic for an unknown stored value', () async {
      final box = await Hive.openBox<dynamic>('mining_preferences');
      await box.put('ocr_scan_trigger', 'not-a-real-mode');

      expect(
        await MiningPreferences.getOcrScanTrigger(),
        OcrScanTrigger.automatic,
      );
    });
  });

  group('ReaderOcrState scan gating', () {
    late Directory tempDirectory;

    UChapDataPreload page(int index) => UChapDataPreload(
      null,
      null,
      null,
      true,
      null,
      index,
      null,
      index,
      localArtifactPath: 'gating-chapter/page-$index.avif',
    );

    setUpAll(() async {
      tempDirectory = await Directory.systemTemp.createTemp(
        'mangatan-ocr-gating-preferences-',
      );
      Hive.init(tempDirectory.path);
    });

    tearDownAll(() async {
      await Hive.close();
      if (await tempDirectory.exists()) {
        await tempDirectory.delete(recursive: true);
      }
    });

    setUp(() async {
      // Other reader tests can already have initialized the live notifier.
      // Use the same setter as both OCR settings screens.
      await ReaderOcrState.setScanTrigger(OcrScanTrigger.manual);
    });

    tearDown(() async {
      ReaderOcrState.cancelScan();
      await ReaderOcrState.setScanTrigger(OcrScanTrigger.automatic);
    });

    test('manual trigger suppresses the automatic chapter scan', () async {
      var prepared = 0;

      await ReaderOcrState.scanChapter(
        [page(0), page(1)],
        preparePage: (_) async {
          prepared++;
          throw StateError('stop before real OCR');
        },
      );

      expect(
        prepared,
        0,
        reason: 'manual mode must not scan pages in the background',
      );
    });

    test('manual request scans only the current page on demand', () async {
      final prepared = <int>[];

      // Opening the chapter at page index 11 (the second of three) stores the
      // pending pages without scanning anything.
      await ReaderOcrState.scanChapter(
        [page(10), page(11), page(12)],
        startIndex: 1,
        preparePage: (target) async {
          prepared.add(target.pageIndex ?? -1);
          throw StateError('stop before real OCR');
        },
      );
      expect(prepared, isEmpty);

      // An explicit user request now runs OCR for ONLY the current page (11),
      // not the whole chapter — this is the issue #35 on-click behavior.
      await ReaderOcrState.scanCurrentPageManually();
      expect(
        prepared,
        [11],
        reason:
            'a manual request must scan only the current page, not the chapter',
      );
    });

    test('switching to manual stops the remaining automatic pages', () async {
      await ReaderOcrState.setScanTrigger(OcrScanTrigger.automatic);
      final prepared = <int>[];
      await ReaderOcrState.scanChapter(
        [page(0), page(1), page(2)],
        preparePage: (target) async {
          prepared.add(target.pageIndex!);
          await ReaderOcrState.setScanTrigger(OcrScanTrigger.manual);
          throw StateError('stop before real OCR');
        },
      );
      expect(prepared, [0]);
      expect(ReaderOcrState.progress.value, isNull);
    });

    test(
      'mounted pages stay idle until a request paints the current page',
      () async {
        final previousEngine = ReaderOcrState.engine.value;
        await ReaderOcrState.setEngine(OcrEnginePreference.mokuroOnly);
        await MiningPreferences.setMokuroWebsiteOcrEnabled(false);
        addTearDown(() => ReaderOcrState.setEngine(previousEngine));
        await File('${tempDirectory.path}/.mokuro').writeAsString(
          jsonEncode({
            'pages': [
              for (final text in ['first', 'second'])
                {
                  'img_width': 100,
                  'img_height': 100,
                  'blocks': [
                    {
                      'box': [0, 0, 80, 80],
                      'lines': [text],
                    },
                  ],
                },
            ],
          }),
        );
        final pages = [page(0), page(1)];
        for (final data in pages) {
          data.directory = tempDirectory;
          final controller = ReaderOcrController(data, imageKey: GlobalKey());
          addTearDown(controller.dispose);
          await controller.load();
          expect(await ReaderOcrState.cachedCharacterCount(data), 0);
        }
        await ReaderOcrState.scanChapter(pages, startIndex: 1);
        await ReaderOcrState.scanCurrentPageManually();
        expect(await ReaderOcrState.cachedCharacterCount(pages.first), 0);
        expect(await ReaderOcrState.cachedCharacterCount(pages.last), 6);
      },
    );

    /// Opens a chapter of [count] pages whose text comes from a Mokuro file,
    /// each page shown by a controller, as in the reader.
    Future<List<UChapDataPreload>> openChapter(
      int count, {
      int? mangaId,
    }) async {
      final previousEngine = ReaderOcrState.engine.value;
      await ReaderOcrState.setEngine(OcrEnginePreference.mokuroOnly);
      await MiningPreferences.setMokuroWebsiteOcrEnabled(false);
      addTearDown(() => ReaderOcrState.setEngine(previousEngine));
      // Its own folder: what was read is remembered by folder and page.
      final folder = await tempDirectory.createTemp('chapter-');
      await File('${folder.path}/.mokuro').writeAsString(
        jsonEncode({
          'pages': [
            for (var i = 0; i < count; i++)
              {
                'img_width': 100,
                'img_height': 100,
                'blocks': [
                  {
                    'box': [0, 0, 80, 80],
                    'lines': ['text'],
                  },
                ],
              },
          ],
        }),
      );
      final chapter = Chapter(id: mangaId, mangaId: mangaId, name: 'Chapter')
        ..manga.value = Manga(
          id: mangaId,
          name: 'Manga',
          source: '',
          sourceId: null,
          author: '',
          artist: '',
          genre: const [],
          imageUrl: '',
          lang: 'ja',
          link: '',
          status: Status.ongoing,
          description: '',
        );
      final pages = [for (var i = 0; i < count; i++) page(i)];
      for (final data in pages) {
        if (mangaId != null) data.chapter = chapter;
        data.directory = folder;
        final controller = ReaderOcrController(data, imageKey: GlobalKey());
        addTearDown(controller.dispose);
      }
      return pages;
    }

    Future<List<int>> textOf(List<UChapDataPreload> pages) async => [
      for (final page in pages) await ReaderOcrState.cachedCharacterCount(page),
    ];

    test('the whole chapter is read on request in manual mode', () async {
      final pages = await openChapter(3);
      await ReaderOcrState.scanChapter(pages, startIndex: 1);
      expect(await textOf(pages), [0, 0, 0]);
      await ReaderOcrState.scanWholeChapterManually();
      expect(await textOf(pages), [4, 4, 4]);
    });

    test('a request shows the overlay when it was hidden', () async {
      final pages = await openChapter(2);
      await ReaderOcrState.scanChapter(pages);
      await ReaderOcrState.setEnabled(false);
      await ReaderOcrState.scanPageManually(pages.last);
      expect(ReaderOcrState.enabled.value, isTrue);
      expect(await textOf(pages), [0, 4]);
    });

    test('removed text stays away until it is asked for again', () async {
      await ReaderOcrState.setScanTrigger(OcrScanTrigger.automatic);
      final pages = await openChapter(3);
      await ReaderOcrState.scanChapter(pages);
      expect(await textOf(pages), [4, 4, 4]);

      await ReaderOcrState.removeOcr();
      expect(await textOf(pages), [0, 0, 0]);
      // Turning the page asks again, as does showing a page anew.
      await ReaderOcrState.scanChapter(pages, startIndex: 1);
      final again = ReaderOcrController(pages[1], imageKey: GlobalKey());
      addTearDown(again.dispose);
      await again.load();
      expect(await textOf(pages), [0, 0, 0]);
      expect(
        ReaderOcrState.enabled.value,
        isTrue,
        reason: 'other manga keep their text',
      );

      await ReaderOcrState.scanCurrentPageManually();
      expect(await textOf(pages), [0, 4, 0]);
      await ReaderOcrState.scanWholeChapterManually();
      expect(await textOf(pages), [4, 4, 4]);
    });

    test('removing drops the pages still being read', () async {
      await ReaderOcrState.setScanTrigger(OcrScanTrigger.automatic);
      final pages = await openChapter(3);
      final prepared = <int>[];
      await ReaderOcrState.scanChapter(
        pages,
        preparePage: (page) async {
          prepared.add(page.pageIndex!);
          if (page.pageIndex == 1) await ReaderOcrState.removeOcr();
        },
      );
      expect(prepared, [0, 1]);
      expect(await textOf(pages), [0, 0, 0]);
      expect(ReaderOcrState.progress.value, isNull);
      await ReaderOcrState.scanWholeChapterManually();
    });

    test('a manga with its own trigger does not follow the default', () async {
      addTearDown(() => ReaderOcrState.setMangaTrigger(7, null));
      final pages = await openChapter(2, mangaId: 7);
      await ReaderOcrState.setMangaTrigger(7, OcrScanTrigger.automatic);
      expect(ReaderOcrState.scanTrigger.value, OcrScanTrigger.manual);
      await ReaderOcrState.scanChapter(pages);
      expect(await textOf(pages), [4, 4]);

      final other = await openChapter(2, mangaId: 8);
      await ReaderOcrState.scanChapter(other);
      expect(await textOf(other), [0, 0]);

      await ReaderOcrState.setScanTrigger(OcrScanTrigger.automatic);
      await ReaderOcrState.setMangaTrigger(7, OcrScanTrigger.manual);
      final next = await openChapter(2, mangaId: 7);
      await ReaderOcrState.scanChapter(next);
      expect(await textOf(next), [0, 0]);
      expect(await MiningPreferences.getMangaOcrScanTriggers(), {
        7: OcrScanTrigger.manual,
      });

      // Back to the default, which reads the open chapter at once.
      await ReaderOcrState.setMangaTrigger(7, null);
      expect(await MiningPreferences.getMangaOcrScanTriggers(), isEmpty);
      for (var i = 0; i < 50 && (await textOf(next)).contains(0); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(await textOf(next), [4, 4]);
    });

    test('one page on request does not stop the whole chapter', () async {
      final pages = await openChapter(3);
      var asked = false;
      await ReaderOcrState.scanChapter(
        pages,
        preparePage: (page) async {
          if (asked) return;
          asked = true;
          unawaited(ReaderOcrState.scanPageManually(pages.last));
        },
      );
      await ReaderOcrState.scanWholeChapterManually();
      for (var i = 0; i < 50 && (await textOf(pages)).contains(0); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(await textOf(pages), [4, 4, 4]);
    });
  });
}
