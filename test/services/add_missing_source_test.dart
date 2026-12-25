import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:bot_toast/bot_toast.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/core/navigation/app_navigator.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/providers/browse_state_provider.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/add_missing_source.dart';
import 'package:mangayomi/services/fetch_item_sources.dart';
import 'package:material_ui/material_ui.dart';

import '../test_utils/isar_library.dart';

void main() {
  late Directory directory;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  setUp(() async {
    directory = Directory.systemTemp.createTempSync('add_missing_source');
    isar = await Isar.open(
      appIsarSchemas,
      directory: directory.path,
      name: 'add_missing_source_${directory.path.hashCode}',
    );
    isar.writeTxnSync(() => isar.settings.putSync(Settings()));
  });

  Manga title({int? sourceId = 7, String lang = 'en'}) {
    final manga = Manga(
      id: 1,
      source: 'Some Source',
      sourceId: sourceId,
      lang: lang,
      author: '',
      artist: '',
      genre: const [],
      imageUrl: '',
      link: '/a',
      name: 'A',
      status: Status.unknown,
      description: '',
      updatedAt: 5,
    );
    isar.writeTxnSync(() => isar.mangas.putSync(manga));
    return manga;
  }

  void listing(int id) => isar.writeTxnSync(
    () => isar.sources.putSync(
      Source(name: 'Some Source', lang: 'en', sourceCodeUrl: 'http://x/a.apk')
        ..id = id
        ..itemType = ItemType.manga,
    ),
  );

  /// Shows the warning for [manga] and presses its "Add source".
  Future<({int added, List<int> installed})> add(
    WidgetTester tester,
    Manga manga, {
    List<Repo> repos = const [],
    VoidCallback? onRefresh,
  }) async {
    var added = 0;
    final installed = <int>[];
    void install(int id) {
      installed.add(id);
      final source = isar.sources.getSync(id)!
        ..isAdded = true
        ..sourceCode = 'code';
      isar.writeTxnSync(() => isar.sources.putSync(source));
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          extensionsRepoStateProvider(ItemType.manga).overrideWithValue(repos),
          fetchItemSourcesListProvider(
            reFresh: true,
            itemType: ItemType.manga,
          ).overrideWith((ref) async => onRefresh?.call()),
          for (final id in [7, 9])
            fetchItemSourcesListProvider(
              id: id,
              reFresh: true,
              itemType: ItemType.manga,
            ).overrideWith((ref) async => install(id)),
        ],
        child: MaterialApp(
          navigatorKey: navigatorKey,
          builder: BotToastInit(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSourceNotInstalled(
                context,
                manga,
                onAdded: () => added++,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Source is not installed!'), findsOneWidget);
    await tester.tap(find.text('Add source'));
    // The database answers in real time.
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    return (added: added, installed: installed);
  }

  Future<void> close(WidgetTester tester) async {
    BotToast.cleanAll();
    await tester.pump(const Duration(minutes: 3));
  }

  testWidgets('installs the listing with the title\'s source id', (
    tester,
  ) async {
    listing(7);
    final result = await add(tester, title());

    expect(result.installed, [7]);
    expect(result.added, 1);
    expect(find.text('Some Source was added.'), findsOneWidget);
    await close(tester);
  });

  testWidgets('reads the repositories, then matches by name and language', (
    tester,
  ) async {
    final result = await add(
      tester,
      title(),
      repos: [Repo(jsonUrl: 'http://x/index.json')],
      onRefresh: () => listing(9),
    );

    expect(result.installed, [9]);
    expect(result.added, 1);
    final stored = isar.mangas.getSync(1)!;
    expect(stored.sourceId, 9, reason: 'matched by id from now on');
    expect(stored.updatedAt, 5, reason: 'not synced to other devices');
    await close(tester);
  });

  testWidgets('asks for a repository when there is none', (tester) async {
    final result = await add(tester, title());

    expect(result.added, 0);
    expect(find.textContaining('Add an extension repository'), findsOneWidget);
    await close(tester);
  });

  testWidgets('says when no repository has it', (tester) async {
    final result = await add(
      tester,
      title(),
      repos: [Repo(jsonUrl: 'http://x/index.json')],
    );

    expect(result.added, 0);
    expect(find.textContaining('was not found'), findsOneWidget);
    await close(tester);
  });
}
