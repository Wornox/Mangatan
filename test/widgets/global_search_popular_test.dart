import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/eval/model/m_pages.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/browse/global_search/global_search_screen.dart';
import 'package:mangayomi/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:mangayomi/services/get_popular.dart';
import 'package:mangayomi/services/http/cloudflare_check.dart';
import 'package:mangayomi/services/popular_snapshots.dart';
import 'package:mangayomi/services/search.dart';
import 'package:mangayomi/utils/headers.dart';

import '../test_utils/isar_library.dart';

/// Discovery shows the Popular lists it saved, and asks the sources again
/// only for Refresh.
void main() {
  late Directory directory;
  late PopularSnapshots snapshots;
  late List<String> requests;
  late Map<String, FutureOr<List<String>> Function()> answers;

  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  void restartApp() => snapshots = PopularSnapshots(
    directory: () async => Directory('${directory.path}/popular'),
  );

  setUp(() async {
    directory = Directory.systemTemp.createTempSync('global_search_popular');
    restartApp();
    requests = [];
    answers = {
      'A': () => ['A1'],
      'B': () => ['B1'],
    };
    isar = await Isar.open(
      [SourceSchema, MangaSchema, ChapterSchema],
      directory: directory.path,
      name: 'global_search_popular',
    );
  });

  void install(ItemType type) => isar.writeTxnSync(
    () => isar.sources.putAllSync([
      for (final (i, name) in ['A', 'B'].indexed)
        Source(id: 100 + i, name: name, lang: 'en', isAdded: true)
          ..itemType = type,
    ]),
  );

  /// What a search returns, by source; one title named 'found' if not set.
  final found = <String, List<String>>{};
  setUp(found.clear);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  Future<void> openDiscovery(WidgetTester tester, ItemType type) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          showNSFWStateProvider.overrideWithValue(true),
          onlyIncludePinnedSourceStateProvider.overrideWithValue(false),
          headersProvider.overrideWith((ref, args) => const {}),
          popularSnapshotsProvider.overrideWithValue(snapshots),
          getPopularProvider.overrideWith((ref, args) async {
            requests.add(args.source.name!);
            final pages = MPages(
              list: [
                for (final name in await answers[args.source.name]!())
                  MManga(name: name, link: '/$name'),
              ],
            );
            unawaited(snapshots.save(args.source, pages));
            return pages;
          }),
          searchProvider.overrideWith((ref, args) async {
            requests.add('search ${args.source.name}');
            return MPages(
              list: [
                for (final name in found[args.source.name] ?? ['found'])
                  MManga(name: name, link: '/$name'),
              ],
            );
          }),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: GlobalSearchScreen(itemType: type),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> prepare(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      final drain = Timer.periodic(
        const Duration(milliseconds: 1),
        (_) => tester.binding.asyncBarrier(),
      );
      try {
        expect(await isar.close(deleteFromDisk: true), isTrue);
      } finally {
        drain.cancel();
      }
      directory.deleteSync(recursive: true);
    });
  }

  for (final type in ItemType.values) {
    testWidgets('${type.name}: loads once, then only on Refresh', (
      tester,
    ) async {
      await prepare(tester);
      install(type);
      await openDiscovery(tester, type);
      expect(find.text('Populars'), findsOneWidget);
      expect(requests, unorderedEquals(['A', 'B']));
      expect(find.text('A1'), findsOneWidget);

      requests.clear();
      await close(tester);
      restartApp();
      await openDiscovery(tester, type);
      expect(requests, isEmpty);
      expect(find.text('A1'), findsOneWidget);
      expect(find.text('B1'), findsOneWidget);

      // The old lists stay until the new ones are there.
      final slow = Completer<List<String>>();
      answers = {
        'A': () => ['A2'],
        'B': () => slow.future,
      };
      await tester.tap(find.text('Refresh'));
      await settle(tester);
      expect(requests, unorderedEquals(['A', 'B']));
      expect(find.text('A2'), findsOneWidget);
      expect(find.text('B1'), findsOneWidget);
      final button = find.ancestor(
        of: find.text('Refresh'),
        matching: find.bySubtype<ButtonStyleButton>(),
      );
      expect(tester.widget<ButtonStyleButton>(button).enabled, isFalse);
      slow.complete(['B2']);
      await settle(tester);
      expect(find.text('B2'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(button).enabled, isTrue);
    });
  }

  testWidgets('a source that fails keeps its list, or is asked once', (
    tester,
  ) async {
    await prepare(tester);
    install(ItemType.manga);
    answers['B'] = () => throw Exception('down');
    await openDiscovery(tester, ItemType.manga);
    expect(find.text('1 source with no results'), findsOneWidget);

    // Not at every visit.
    requests.clear();
    await close(tester);
    await openDiscovery(tester, ItemType.manga);
    expect(requests, isEmpty);
    expect(find.text('1 source with no results'), findsOneWidget);

    answers = {
      'A': () => throw Exception('down'),
      'B': () => ['B1'],
    };
    await tester.tap(find.text('Refresh'));
    await settle(tester);
    expect(find.text('A1'), findsOneWidget);
    expect(
      find.text('Could not refresh, showing the saved list'),
      findsOneWidget,
    );
    expect(find.text('B1'), findsOneWidget);
    expect(find.text('1 source with no results'), findsNothing);
  });

  testWidgets('a blocked source keeps its list and stays listed', (
    tester,
  ) async {
    await prepare(tester);
    install(ItemType.manga);
    final original = CloudflareChecks.instance;
    addTearDown(() => CloudflareChecks.instance = original);
    CloudflareChecks.instance = CloudflareChecks(
      runner: (url) async => CloudflareOutcome.needsPerson,
    );
    answers['B'] = () => throw const SourceBlockedException('https://b.test');
    await openDiscovery(tester, ItemType.manga);
    expect(
      find.text('Cloudflare wants a person to check. Tap to open the page'),
      findsOneWidget,
    );

    // Listed again without asking.
    requests.clear();
    await close(tester);
    await openDiscovery(tester, ItemType.manga);
    expect(requests, isEmpty);
    expect(
      find.text('Cloudflare wants a person to check. Tap to open the page'),
      findsOneWidget,
    );

    answers = {
      'A': () => throw const SourceBlockedException('https://a.test'),
      'B': () => ['B1'],
    };
    await tester.tap(find.text('Refresh'));
    await settle(tester);
    expect(find.text('A1'), findsOneWidget);
    expect(find.text('B1'), findsOneWidget);
    expect(
      find.text('Cloudflare wants a person to check. Tap to open the page'),
      findsOneWidget,
    );
  });

  testWidgets('a list loaded on the page of a source shows up', (tester) async {
    await prepare(tester);
    install(ItemType.manga);
    answers['B'] = () => <String>[];
    await openDiscovery(tester, ItemType.manga);
    expect(find.text('1 source with no results'), findsOneWidget);
    await snapshots.save(
      Source(id: 101, name: 'B', lang: 'en'),
      MPages(
        list: [MManga(name: 'B9', link: '/B9')],
      ),
    );
    await settle(tester);
    expect(find.text('B9'), findsOneWidget);
    expect(find.text('1 source with no results'), findsNothing);
    expect(requests, unorderedEquals(['A', 'B']));
  });

  testWidgets('a search shows only titles that match', (tester) async {
    found['A'] = ['Mr. Kim', 'My Mr. Right Is a Zombie', 'Mr. Zombie'];
    found['B'] = ['Zombie-Loan', 'One Piece'];
    await prepare(tester);
    install(ItemType.manga);
    await openDiscovery(tester, ItemType.manga);
    await tester.enterText(find.byType(TextFormField), 'mr zombie');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);

    expect(find.text('Mr. Kim'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Mr. Zombie')).dx,
      lessThan(tester.getTopLeft(find.text('My Mr. Right Is a Zombie')).dx),
    );
    expect(find.text('Zombie-Loan'), findsNothing);
    await tester.tap(find.text('1 source with no results'));
    await settle(tester);
    expect(
      find.text('No good match. Tap to see 2 other titles'),
      findsOneWidget,
    );
  });

  testWidgets('a search has no Populars line and leaves the lists', (
    tester,
  ) async {
    await prepare(tester);
    install(ItemType.manga);
    await openDiscovery(tester, ItemType.manga);
    requests.clear();
    await tester.enterText(find.byType(TextFormField), 'found');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(requests, unorderedEquals(['search A', 'search B']));
    expect(find.text('Populars'), findsNothing);

    requests.clear();
    final field = tester.element(find.byType(TextFormField));
    await tester.tap(
      find.byTooltip(MaterialLocalizations.of(field).clearButtonTooltip),
    );
    await settle(tester);
    expect(requests, isEmpty);
    expect(find.text('A1'), findsOneWidget);
  });
}
