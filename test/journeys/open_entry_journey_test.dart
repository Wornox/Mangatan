// "Open entry" on a title's page: next to Webview, offering the trackers
// that have a page for that kind of title.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/widgets/open_tracker_entry_dialog.dart';

import 'harness/journey.dart';

void main() {
  for (final (type, trackers) in [
    (ItemType.manga, 3),
    (ItemType.anime, 5),
    (ItemType.novel, 3),
  ]) {
    testWidgets('a ${type.name} offers $trackers tracker sites', (
      tester,
    ) async {
      late Manga manga;
      final j = await Journey.start(
        tester,
        window: phoneWindow,
        arrange: (seed) async {
          manga = await seed.manga('Pluto', type: type, local: false);
        },
      );
      unawaited(j.router.push('/manga-reader/detail', extra: manga.id));
      await j.settle();
      await j.waitFor(find.text('Webview'));
      final webview = tester.getTopLeft(find.text('Webview'));
      final openEntry = tester.getTopLeft(find.text('Open entry'));
      expect(openEntry.dy, webview.dy);
      expect(openEntry.dx, greaterThan(webview.dx));

      await j.tap(find.text('Open entry'));
      await j.waitFor(find.byType(OpenTrackerEntryDialog));
      for (final (index, name) in [
        'MyAnimeList',
        'AniList',
        'Kitsu',
        'Simkl',
        'Trakt',
      ].indexed) {
        expect(
          find.text(name),
          index < trackers ? findsOneWidget : findsNothing,
        );
      }
    });
  }
}
