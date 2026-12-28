import 'dart:io';

import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/browse/browse_screen.dart';
import 'package:mangayomi/modules/browse/extension/extension_screen.dart';
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/eval/model/m_pages.dart';
import 'package:mangayomi/modules/browse/sources/sources_screen.dart';
import 'package:mangayomi/providers/reader_state_provider.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/get_popular.dart';
import 'package:mangayomi/services/popular_snapshots.dart';
import 'package:mangayomi/services/search.dart';
import 'package:mangayomi/utils/headers.dart';
import 'package:shiori/shiori.dart';

void main() {
  late Directory dir;
  late Isar db;

  setUpAll(() async {
    await Isar.initializeIsarCore(download: true);
    dir = await Directory.systemTemp.createTemp('mangayomi-browse-');
    db = await StorageProvider().initDB(dir.path);
    app.isar = db;
    await db.writeTxn(
      () => db.sources.put(
        Source(
          id: 1,
          name: 'Demo',
          lang: 'en',
          isAdded: true,
          isActive: true,
          itemType: ItemType.manga,
        ),
      ),
    );
  });

  tearDownAll(() async {
    await db.close(deleteFromDisk: true);
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> unmountBrowse(WidgetTester tester) async {
    // Let the source and extension watches unsubscribe before Isar closes.
    await tester.pumpWidget(const SizedBox.shrink());
    await settle(tester);
  }

  /// What the sources were asked, by name: 'popular' or the searched title.
  final requests = <(String, String)>[];
  setUp(requests.clear);

  Future<void> pumpBrowse(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          headersProvider.overrideWith((ref, args) => const {}),
          popularSnapshotsProvider.overrideWithValue(
            PopularSnapshots(directory: () async => dir),
          ),
          getPopularProvider.overrideWith((ref, args) async {
            requests.add((args.source.name!, 'popular'));
            return MPages(
              list: [MManga(name: '${args.source.name} popular', link: '/p')],
            );
          }),
          searchProvider.overrideWith((ref, args) async {
            requests.add((args.source.name!, args.query));
            return MPages(
              list: [MManga(name: args.query, link: '/s')],
            );
          }),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const BrowseScreen()),
            ],
          ),
          theme: buildShioriTheme(
            brightness: Brightness.dark,
            colors: FlexColor.schemesList[2].dark,
            tintSurfaces: false,
            blendLevel: 10,
            density: ShioriDensity.phone,
          ),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
  }

  testWidgets('opens on Search, and a swipe moves to Sources and Extensions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpBrowse(tester);
    await settle(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(BrowseScreen)),
    )!;

    // Search is the first of the three tabs, not a button of the app bar.
    expect(find.byTooltip(l10n.global_search), findsNothing);
    expect(
      [
        for (final tab in tester.widgetList<Tab>(find.byType(Tab)))
          if (tab.text != null) tab.text,
      ],
      ['Search', 'Sources'],
    );
    expect(find.byType(SourcesScreen), findsNothing);
    expect(find.text('Demo popular'), findsOneWidget);
    // The other media wait until they are opened.
    expect(requests, [('Demo', 'popular')]);

    // A swipe on the empty part below the covers.
    await tester.flingFrom(const Offset(350, 800), const Offset(-300, 0), 1000);
    await settle(tester);
    expect(find.byType(SourcesScreen), findsOneWidget);

    await tester.fling(find.byType(SourcesScreen), const Offset(-300, 0), 1000);
    await settle(tester);

    expect(find.byType(ExtensionScreen), findsOneWidget);
    expect(find.byType(SourcesScreen), findsNothing);
    await unmountBrowse(tester);
  });

  testWidgets('Search keeps its results and finds newly added sources', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpBrowse(tester);
    await settle(tester);
    // The keyboard stays away until the field is tapped.
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.enterText(find.byType(TextFormField), 'one piece');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.text('one piece'), findsNWidgets(2));
    requests.clear();

    await tester.tap(find.text('Sources'));
    await settle(tester);
    await tester.tap(find.text('Search'));
    await settle(tester);
    expect(find.text('one piece'), findsNWidgets(2));
    expect(requests, isEmpty);

    // Installed while another tab is open.
    await tester.tap(find.text('Sources'));
    await settle(tester);
    await tester.runAsync(
      () => db.writeTxn(
        () => db.sources.put(
          Source(
            id: 2,
            name: 'Added',
            lang: 'en',
            isAdded: true,
            isActive: true,
            itemType: ItemType.manga,
          ),
        ),
      ),
    );
    await settle(tester);
    expect(requests, isEmpty);
    await tester.tap(find.text('Search'));
    await settle(tester);
    expect(requests, contains(('Added', 'one piece')));

    await tester.tap(
      find.byTooltip(
        MaterialLocalizations.of(tester.element(find.byType(TextFormField)))
            .clearButtonTooltip,
      ),
    );
    await settle(tester);
    expect(find.text('Populars'), findsOneWidget);
    expect(find.text('Demo popular'), findsOneWidget);
    await tester.runAsync(() => db.writeTxn(() => db.sources.delete(2)));
    await unmountBrowse(tester);
  });

  testWidgets('updates media segments live when types are hidden in settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpBrowse(tester);
    await settle(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(BrowseScreen)),
    );

    var segmented = tester.widget<ShioriSegmentedControl<ItemType>>(
      find.byType(ShioriSegmentedControl<ItemType>),
    );
    expect(segmented.segments.map((s) => s.value).toList(), [
      ItemType.manga,
      ItemType.anime,
      ItemType.novel,
    ]);

    // Disable Manga while BrowseScreen stays mounted.
    container.read(hideItemsStateProvider.notifier).set(['/MangaLibrary']);
    await settle(tester);

    segmented = tester.widget<ShioriSegmentedControl<ItemType>>(
      find.byType(ShioriSegmentedControl<ItemType>),
    );
    expect(segmented.segments.map((s) => s.value).toList(), [
      ItemType.anime,
      ItemType.novel,
    ]);
    expect(segmented.selected, ItemType.anime);

    // Disable Novel as well -> only Anime remains, media switch hides.
    container.read(hideItemsStateProvider.notifier).set([
      '/MangaLibrary',
      '/NovelLibrary',
    ]);
    await settle(tester);

    expect(find.byType(ShioriSegmentedControl<ItemType>), findsNothing);

    // Re-enable all types -> media switch returns with all 3 types.
    container.read(hideItemsStateProvider.notifier).set([]);
    await settle(tester);

    segmented = tester.widget<ShioriSegmentedControl<ItemType>>(
      find.byType(ShioriSegmentedControl<ItemType>),
    );
    expect(segmented.segments.map((s) => s.value).toList(), [
      ItemType.manga,
      ItemType.anime,
      ItemType.novel,
    ]);
    await unmountBrowse(tester);
  });
}
