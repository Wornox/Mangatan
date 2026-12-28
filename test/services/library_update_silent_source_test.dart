// ignore_for_file: depend_on_referenced_packages

import 'dart:async';
import 'dart:io';

import 'package:bot_toast/bot_toast.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/category.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/download.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/models/update.dart';
import 'package:mangayomi/modules/library/widgets/library_update_runner.dart';
import 'package:mangayomi/services/get_detail.dart';
import 'package:mangayomi/services/library_updater.dart';
import 'package:mangayomi/services/update_manga_detail_providers.dart';
import 'package:material_ui/material_ui.dart';

Manga _entry(int id, int source) => Manga(
  id: id,
  name: 'Title $id',
  sourceId: source,
  source: 'Source $source',
  lang: 'en',
  link: '/$id',
  author: '',
  artist: '',
  genre: [],
  imageUrl: '',
  status: Status.ongoing,
  description: '',
  favorite: true,
);

/// Source 1 fails at once, which is an answer; source 2 never answers.
void main() {
  late Directory directory;
  late Isar db;
  late List<String> asked;
  late List<Manga> entries;

  setUpAll(() => Isar.initializeIsarCore(download: true));
  setUp(() async {
    asked = [];
    entries = [_entry(1, 1), _entry(2, 2), _entry(3, 2), _entry(4, 1)];
    directory = await Directory.systemTemp.createTemp('silent-source-');
    db = await Isar.open(
      [
        MangaSchema,
        ChapterSchema,
        CategorySchema,
        SettingsSchema,
        SourceSchema,
        UpdateSchema,
        HistorySchema,
        DownloadSchema,
      ],
      directory: directory.path,
      name: 'silent_source',
    );
    app.isar = db;
    db.writeTxnSync(() {
      db.settings.putSync(Settings());
      db.sources.putAllSync([
        for (final id in [1, 2])
          Source(id: id, name: 'Source $id', lang: 'en', isAdded: true),
      ]);
      db.mangas.putAllSync(entries);
    });
  });
  tearDown(() async {
    await db.close(deleteFromDisk: true);
    await directory.delete(recursive: true);
  });

  final overrides = [
    getDetailProvider.overrideWith((ref, args) {
      asked.add(args.url);
      return args.source.id == 1
          ? Future<MManga>.error('gone')
          : Completer<MManga>().future;
    }),
  ];

  testWidgets('a silent source fails and the update goes on', (tester) async {
    final container = ProviderContainer(
      overrides: overrides,
      retry: (_, _) => null, // As in main.dart.
    );
    addTearDown(container.dispose);
    final updater = container.read(libraryUpdateProvider.notifier)..begin();
    LibraryUpdateResult? result;
    unawaited(
      updater
          .runUpdate(mangaList: entries, itemtype: 'Manga')
          .then((value) => result = value),
    );
    await tester.pump(sourceAnswerLimit - const Duration(seconds: 1));
    expect(result, isNull);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));

    expect(result?.failures.map((f) => f.mangaId), [1, 2, 3, 4]);
    expect(result!.failures[1].error, contains('Source 2 did not answer'));
    // Title 3 is not asked: its source just ran out of time.
    expect(asked, ['/1', '/2', '/4']);
  });

  testWidgets('the popup stays while a source is slow, and Stop ends it', (
    tester,
  ) async {
    late WidgetRef ref;
    late BuildContext context;
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        retry: (_, _) => null,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: BotToastInit(),
          navigatorObservers: [BotToastNavigatorObserver()],
          home: Consumer(
            builder: (c, r, _) {
              ref = r;
              context = c;
              return const Scaffold();
            },
          ),
        ),
      ),
    );
    await tester.pump();
    var done = false;
    unawaited(
      updateLibrary(
        ref: ref,
        context: context,
        mangaList: entries,
        itemType: ItemType.manga,
      ).then((_) => done = true),
    );
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 10));
    }
    expect(
      find.text('Updating library (1 / 4) - Failed: 1\nTitle 2 • Source 2'),
      findsOneWidget,
    );
    expect(find.textContaining('Updating library'), findsOneWidget);

    final container = ProviderScope.containerOf(context);
    container.read(libraryUpdateProvider.notifier).requestCancel();
    await tester.pump();
    expect(container.read(libraryUpdateProvider).running, isFalse);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Updating library'), findsNothing);
    expect(
      find.text('Library update stopped: 1 of 4 checked, 1 failed'),
      findsOneWidget,
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(done, isTrue);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Only the source that answers, so this one ends by itself.
    unawaited(
      updateLibrary(
        ref: ref,
        context: context,
        mangaList: [entries.first, entries.last],
        itemType: ItemType.manga,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.text('Library update finished: 2 of 2 checked, 2 failed'),
      findsOneWidget,
    );

    // Lets the request that was left behind reach its limit.
    await tester.pump(sourceAnswerLimit);
  });
}
