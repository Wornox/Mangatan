import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/sync_preference.dart';
import 'package:mangayomi/modules/more/settings/sync/sync.dart';
import 'package:mangayomi/modules/more/settings/sync/widgets/sync_listile.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../test_utils/isar_library.dart';

void main() {
  late Directory directory;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  // Never closed: closing waits on the screen's database watch, which the
  // widget test's fake clock never lets finish. The process ends with it.
  setUp(() async {
    directory = Directory.systemTemp.createTempSync('device_sync_entry');
    isar = await Isar.open(
      appIsarSchemas,
      directory: directory.path,
      name: 'device_sync_entry_${directory.path.hashCode}',
    );
    isar.writeTxnSync(() => isar.settings.putSync(Settings()));
  });

  Future<void> open(WidgetTester tester, SyncPreference preference) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    isar.writeTxnSync(() => isar.syncPreferences.putSync(preference));
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const SyncScreen()),
        GoRoute(path: '/deviceSync', builder: (_, _) => const Text('pairing')),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    // The screen is built from a database watch, which answers in real time.
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
  }

  testWidgets('native sync leads to device pairing', (tester) async {
    await open(tester, SyncPreference(syncId: 1, syncOn: true));

    expect(find.byType(SyncListile), findsOneWidget);
    await tester.tap(find.text('Sync between your devices'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('pairing'), findsOneWidget);
  });

  testWidgets('a hosting device needs no server login', (tester) async {
    await open(
      tester,
      SyncPreference(
        syncId: 1,
        server: SyncPreference.thisDeviceHost,
        syncOn: true,
      ),
    );

    expect(find.byType(SyncListile), findsNothing);
    final sync = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.sync),
    );
    expect(sync.onPressed, isNotNull);
  });

  testWidgets('Chimahon sync offers no device pairing', (tester) async {
    await open(
      tester,
      SyncPreference(syncId: 1, syncOn: true, syncMode: SyncMode.chimahon),
    );

    expect(find.text('Sync between your devices'), findsNothing);
    expect(find.byType(SyncListile), findsOneWidget);
  });
}
