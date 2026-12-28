import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/modules/anime/utils/stream_choice.dart';
import 'package:mangayomi/modules/manga/detail/widgets/stream_choice_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

void main() {
  testWidgets('loads the mirrors and selects a version and mirror', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildShioriTheme(
          brightness: Brightness.dark,
          colors: FlexColor.schemesList[2].dark,
          tintSurfaces: false,
          blendLevel: 10,
          density: ShioriDensity.phone,
        ),
        home: Scaffold(
          body: StreamChoicePanel(
            mangaId: 1,
            initial: const StreamChoice(),
            loadStreams: () async => [
              Video('a', '1080p - ZokoAnime [Sub]', 'a'),
              Video('b', '1080p - ZokoStream [Dub]', 'b'),
            ],
          ),
        ),
      ),
    );
    bool selected(String label) => tester
        .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label))
        .selected;

    expect(find.text('ZokoAnime'), findsNothing);
    await tester.tap(find.text('Load servers'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ZokoStream'));
    await tester.tap(find.text('Dub'));
    await tester.pumpAndSettle();
    expect(selected('ZokoStream'), isTrue);
    expect(selected('Dub'), isTrue);
    expect(selected('ZokoAnime'), isFalse);
    expect(tester.takeException(), isNull);
  });
}
