import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/track_search.dart';
import 'package:mangayomi/modules/tracker_library/tracker_item_card.dart';
import 'package:mangayomi/modules/widgets/open_tracker_entry_dialog.dart';
import 'package:mangayomi/services/discovery/tracker_entry_link.dart';
import 'package:shiori/shiori.dart';

void main() {
  Future<AppLocalizations> pump(
    WidgetTester tester,
    TrackSearch track, {
    int? mangaId,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: TrackerItemCard(
            track: track,
            itemType: ItemType.manga,
            mangaId: mangaId,
          ),
        ),
      ),
    );
    await tester.pump();
    return AppLocalizations.of(tester.element(find.byType(TrackerItemCard)))!;
  }

  testWidgets('shows the entry and the add action', (tester) async {
    final l10n = await pump(
      tester,
      TrackSearch(title: 'Pluto', score: 8.5, totalChapter: 65, summary: ''),
    );
    expect(find.text('Pluto'), findsOneWidget);
    expect(find.text('★ 8.5 · 65 ${l10n.chapters}'), findsOneWidget);
    expect(
      find.widgetWithText(ShioriButton, l10n.track_library_add),
      findsOneWidget,
    );
    // Not in the library.
    expect(find.text(l10n.track_library_navigate), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offers to open it in the library when it is there', (
    tester,
  ) async {
    final l10n = await pump(
      tester,
      TrackSearch(
        title: 'Pluto',
        summary: '',
        trackingUrl: 'https://example.org/pluto',
      ),
      mangaId: 1,
    );
    expect(find.text(l10n.track_library_navigate), findsOneWidget);
  });

  testWidgets('Open entry offers the trackers with a page for it', (
    tester,
  ) async {
    final l10n = await pump(
      tester,
      TrackSearch(title: 'Pluto', summary: '', syncId: 2, mediaId: 30099),
    );
    await tester.tap(find.widgetWithText(ShioriButton, l10n.open_entry));
    await tester.pumpAndSettle();
    expect(find.text('MyAnimeList'), findsOneWidget);
    expect(find.text('AniList'), findsOneWidget);
    expect(find.text('Kitsu'), findsOneWidget);
    expect(find.text('Simkl'), findsNothing);
  });

  testWidgets('picking a tracker opens the page and closes the selector', (
    tester,
  ) async {
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => OpenTrackerEntryDialog(
                entry: TrackerEntry.fromSearch(
                  TrackSearch(title: 'Pluto', syncId: 2, mediaId: 30099),
                  ItemType.manga,
                ),
                open: (url) async {
                  opened.add(url);
                  return true;
                },
              ),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AniList'));
    await tester.pumpAndSettle();
    expect(opened, ['https://anilist.co/manga/30099']);
    expect(find.byType(OpenTrackerEntryDialog), findsNothing);
  });
}
