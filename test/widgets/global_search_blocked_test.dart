import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/eval/model/m_pages.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/browse/global_search/global_search_screen.dart';
import 'package:mangayomi/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:mangayomi/services/http/cloudflare_check.dart';
import 'package:mangayomi/services/search.dart';
import 'package:mangayomi/utils/headers.dart';
import 'package:material_ui/material_ui.dart';

import '../test_utils/isar_library.dart';

/// Blocked sources are listed apart from those that found nothing, and move
/// to the results once their check has passed.
void main() {
  late Directory directory;
  const names = [
    'Works',
    'Passes',
    'Person',
    'Second',
    'Stubborn',
    'Empty',
    'Broken',
    'Busy',
    'Refused',
    'Gone',
  ];
  final original = CloudflareChecks.instance;

  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
    directory = Directory.systemTemp.createTempSync('global_search_blocked');
  });
  tearDownAll(() => directory.deleteSync(recursive: true));
  tearDown(() => CloudflareChecks.instance = original);

  testWidgets('lists blocked sources and retries them after a pass', (
    tester,
  ) async {
    isar = (await tester.runAsync(
      () => Isar.open(
        [SourceSchema, MangaSchema, ChapterSchema, SettingsSchema],
        directory: directory.path,
        name: 'global_search_blocked',
      ),
    ))!;
    isar.writeTxnSync(() => isar.settings.putSync(Settings()..id = 227));
    isar.writeTxnSync(
      () => isar.sources.putAllSync([
        for (var i = 0; i < names.length; i++)
          Source(
            id: 100 + i,
            name: names[i],
            lang: 'en',
            baseUrl: 'https://${names[i].toLowerCase()}.test',
            isAdded: true,
            itemType: ItemType.manga,
          ),
      ]),
    );
    final gate = Completer<void>();
    final secondTry = Completer<void>();
    var checksOfSecond = 0;
    CloudflareChecks.instance = CloudflareChecks(
      maxConcurrent: 9,
      runner: (url) async {
        await gate.future;
        if (url.contains('second')) {
          if (++checksOfSecond == 1) return CloudflareOutcome.needsPerson;
          await secondTry.future;
        }
        return switch (Uri.parse(url).host) {
          'person.test' => CloudflareOutcome.needsPerson,
          'refused.test' => CloudflareOutcome.refused,
          'gone.test' => CloudflareOutcome.pageMissing,
          _ => CloudflareOutcome.passed,
        };
      },
    );
    final asked = <String, int>{};

    await tester.binding.setSurfaceSize(const Size(1200, 4000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      final drain = Timer.periodic(
        const Duration(milliseconds: 1),
        (_) => tester.binding.asyncBarrier(),
      );
      try {
        await isar.close(deleteFromDisk: true);
      } finally {
        drain.cancel();
      }
    });
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          showNSFWStateProvider.overrideWithValue(true),
          onlyIncludePinnedSourceStateProvider.overrideWithValue(false),
          headersProvider.overrideWith((ref, args) => const {}),
          searchProvider.overrideWith((ref, args) async {
            final name = args.source.name!;
            final url = args.source.baseUrl!;
            final times = asked[name] = (asked[name] ?? 0) + 1;
            if (name == 'Empty') return MPages(list: []);
            // This one reads the error page as an empty result.
            if (name == 'Busy') {
              ChallengeDeferral.noteError('$url/search', 503);
              return MPages(list: []);
            }
            // An error that did not cost any titles does not matter.
            if (name == 'Works') ChallengeDeferral.noteError(url, 503);
            if (name == 'Broken') throw StateError('no filters');
            // This extension reads the block page as an empty result.
            if (name == 'Passes' && times == 1) {
              ChallengeDeferral.note('$url/search', 403);
              return MPages(list: []);
            }
            if (name == 'Second' && times == 1) {
              throw SourceBlockedException(url);
            }
            if (const {
              'Person',
              'Stubborn',
              'Refused',
              'Gone',
            }.contains(name)) {
              throw SourceBlockedException(url);
            }
            return MPages(
              list: [MManga(name: '$name found', link: '/x')],
            );
          }),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: GlobalSearchScreen(search: 'found', itemType: ItemType.manga),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Works found'), findsOneWidget);
    expect(find.text('6 sources blocked the request'), findsOneWidget);
    expect(find.text('Checking the page in the background'), findsNWidgets(6));
    expect(find.text('1 source with no results'), findsOneWidget);
    expect(find.text('2 sources failed'), findsOneWidget);

    gate.complete();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Passes found'), findsOneWidget);
    expect(find.text('5 sources blocked the request'), findsOneWidget);
    expect(find.textContaining('Cloudflare wants a person'), findsNWidgets(2));

    // Its check is tried again behind the scenes, and passes this time.
    secondTry.complete();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Second found'), findsOneWidget);
    expect(find.text('4 sources blocked the request'), findsOneWidget);
    expect(find.textContaining('Cloudflare wants a person'), findsOneWidget);
    expect(find.textContaining('still blocks the app'), findsOneWidget);
    expect(find.textContaining('itself blocks this'), findsOneWidget);
    expect(find.textContaining('(404)'), findsOneWidget);
    expect(asked, {
      'Works': 1,
      'Passes': 2,
      'Person': 1,
      'Second': 2,
      'Stubborn': 2,
      'Empty': 1,
      'Broken': 1,
      'Busy': 1,
      'Refused': 1,
      'Gone': 2,
    });
  });
}
