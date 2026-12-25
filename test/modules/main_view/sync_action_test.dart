import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/sync_preference.dart';
import 'package:mangayomi/modules/main_view/main_screen.dart';
import 'package:mangayomi/modules/main_view/nav_groups.dart';
import 'package:mangayomi/modules/main_view/providers/migration.dart';
import 'package:mangayomi/modules/main_view/providers/tv_mode_provider.dart';
import 'package:mangayomi/modules/manga/detail/providers/state_providers.dart';
import 'package:mangayomi/modules/more/providers/downloaded_only_state_provider.dart';
import 'package:mangayomi/modules/more/providers/incognito_mode_state_provider.dart';
import 'package:mangayomi/modules/more/settings/sync/providers/sync_providers.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/providers/reader_state_provider.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/router/router.dart';
import 'package:mangayomi/services/sync/chimahon_download_plan.dart';
import 'package:mangayomi/services/sync/sync_transport.dart';
import 'package:mangayomi/services/sync_server.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory dir;

  setUpAll(() async {
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    try {
      await Isar.initializeIsarCore(download: true);
    } finally {
      HttpOverrides.global = overrides;
    }
    dir = await Directory.systemTemp.createTemp('mangayomi-sync-action-');
    app.isar = await StorageProvider().initDB(dir.path);
  });

  tearDownAll(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  final ready = SyncPreference(
    syncId: 1,
    syncOn: true,
    server: SyncPreference.thisDeviceHost,
  );

  Future<GoRouter> open(
    WidgetTester tester,
    SyncPreference preference, {
    _FakeSyncServer? server,
    Size size = const Size(800, 600),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      navigatorKey: navigatorKey,
      initialLocation: '/more',
      routes: [
        ShellRoute(
          builder: (context, state, child) => MainScreen(child: child),
          routes: [
            GoRoute(path: '/more', builder: (_, _) => const _Page()),
            GoRoute(path: '/dictionaryLookup', builder: (_, _) => Container()),
          ],
        ),
        GoRoute(path: '/sync', builder: (_, _) => const Text('sync settings')),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          migrationProvider.overrideWith((ref) async {}),
          navigationOrderStateProvider.overrideWithValue(const [
            '/more',
            '/dictionaryLookup',
            navSyncAction,
          ]),
          hideItemsStateProvider.overrideWithValue(const []),
          mergeLibraryNavMobileStateProvider.overrideWithValue(false),
          animeOnlyTvModeProvider.overrideWith(_NoTvMode.new),
          l10nLocaleStateProvider.overrideWithValue(const Locale('en')),
          downloadedOnlyStateProvider.overrideWithValue(false),
          incognitoModeStateProvider.overrideWithValue(false),
          isLongPressedStateProvider.overrideWithValue(false),
          routerCurrentLocationStateProvider.overrideWithValue('/more'),
          synchingProvider(syncId: 1).overrideWithValue(preference),
          if (server != null)
            syncServerProvider(syncId: 1).overrideWith(() => server),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    // MainScreen's deferred startup work.
    addTearDown(() => tester.pump(const Duration(seconds: 5)));
    return router;
  }

  String path(GoRouter router) =>
      router.routerDelegate.currentConfiguration.uri.path;

  testWidgets('says that sync is off and offers the settings', (tester) async {
    final router = await open(tester, SyncPreference(syncId: 1));

    await tester.tap(find.byIcon(Icons.sync));
    await tester.pumpAndSettle();

    expect(find.textContaining('Sync is turned off'), findsOneWidget);
    expect(path(router), '/more');
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
      0,
    );

    await tester.tap(find.text('Open sync settings'));
    await tester.pumpAndSettle();
    expect(find.text('sync settings'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('says that nothing is paired or logged in', (tester) async {
    await open(tester, SyncPreference(syncId: 1, syncOn: true));

    await tester.tap(find.byIcon(Icons.sync));
    await tester.pumpAndSettle();

    expect(find.textContaining('Sync is not set up'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('runs one sync at a time and shows it running', (tester) async {
    final server = _FakeSyncServer();
    final router = await open(tester, ready, server: server);

    await tester.tap(find.byIcon(Icons.sync));
    await tester.pump();
    final spinner = find.byType(CircularProgressIndicator);
    expect(spinner, findsOneWidget);
    await tester.tap(spinner);
    await tester.pump();
    expect(server.calls, 1);

    server.finish.complete();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.sync), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(path(router), '/more');
    await tester.pump(const Duration(seconds: 5));
  });

  for (final (name, failure, text) in [
    ('an unreachable server', const SocketException('no'), 'could not be'),
    ('a refusing server', SyncRefused(403), 'refused this device (HTTP 403)'),
  ]) {
    testWidgets('reports $name', (tester) async {
      final server = _FakeSyncServer(failure: failure)..finish.complete();
      await open(tester, ready, server: server);

      await tester.tap(find.byIcon(Icons.sync));
      await tester.pumpAndSettle();

      expect(find.textContaining(text), findsOneWidget);
      expect(find.text('Details'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('a narrow desktop window moves the navigation to the bottom', (
    tester,
  ) async {
    await open(tester, ready);
    expect(find.byType(NavigationRail), findsOneWidget);
    final page = tester.state(find.byType(_Page));

    tester.view.physicalSize = const Size(500, 900);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byIcon(Icons.sync), findsOneWidget);
    expect(tester.state(find.byType(_Page)), same(page), reason: 'kept alive');

    tester.view.physicalSize = const Size(1200, 500);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.state(find.byType(_Page)), same(page));
    await tester.pump(const Duration(seconds: 5));
  }, skip: !(Platform.isLinux || Platform.isWindows || Platform.isMacOS));

  test('the sync entry does not change how destinations group', () {
    const pages = [
      '/MangaLibrary',
      '/AnimeLibrary',
      '/updates',
      '/history',
      '/browse',
      '/more',
    ];
    expect(groupDestinations([...pages, navSyncAction]), [
      ...groupDestinations(pages),
      navSyncAction,
    ]);
  });
}

class _Page extends StatefulWidget {
  const _Page();

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

class _FakeSyncServer extends SyncServer {
  _FakeSyncServer({this.failure});

  final Object? failure;
  final finish = Completer<void>();
  var calls = 0;

  @override
  Future<bool> startSync(
    AppLocalizations? l10n,
    bool silent, {
    bool upload = false,
    bool download = false,
    bool bypassRestoreGuard = false,
    bool scheduled = false,
    Future<bool> Function(ChimahonDownloadPlan plan)? confirmChimahonDownload,
    void Function(Object error, StackTrace stack)? onFailure,
  }) async {
    calls++;
    await finish.future;
    if (failure == null) return true;
    onFailure?.call(failure!, StackTrace.current);
    return false;
  }
}

class _NoTvMode extends AnimeOnlyTvMode {
  @override
  bool build() => false;
}
