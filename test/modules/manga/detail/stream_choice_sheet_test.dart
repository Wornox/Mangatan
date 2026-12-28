import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/modules/anime/utils/stream_choice.dart';
import 'package:mangayomi/modules/manga/detail/widgets/stream_choice_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

Widget _app(Widget child) => MaterialApp(
  theme: buildShioriTheme(
    brightness: Brightness.dark,
    colors: FlexColor.schemesList[2].dark,
    tintSurfaces: false,
    blendLevel: 10,
    density: ShioriDensity.phone,
  ),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('loads the mirrors and selects one', (tester) async {
    await tester.pumpWidget(
      _app(
        StreamChoicePanel(
          mangaId: 1,
          initial: const StreamChoice(),
          loadStreams: () async => [
            Video('a', '1080p - ZokoAnime [Sub]', 'a'),
            Video('b', '1080p - ZokoStream [Dub]', 'b'),
          ],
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
    await tester.pumpAndSettle();
    expect(selected('ZokoStream'), isTrue);
    expect(selected('ZokoAnime'), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('languages are reordered by dragging, Settings stays last', (
    tester,
  ) async {
    var order = const LanguageOrder(['ja', 'en', 'de']);
    var opened = false;
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) => LanguageDropdown(
            title: 'Audio',
            order: order,
            defaults: const ['ja', 'en', 'de'],
            onChanged: (value) => setState(() => order = value),
            onSettings: () => opened = true,
          ),
        ),
      ),
    );
    expect(find.text('From Settings'), findsOneWidget);
    await tester.tap(find.text('Audio'));
    await tester.pumpAndSettle();

    final handles = find.byIcon(Icons.drag_handle);
    final drag = await tester.startGesture(tester.getCenter(handles.at(1)));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await drag.moveBy(const Offset(0, -20));
      await tester.pump();
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(order.codes, ['en', 'ja', 'de']);
    expect(order.own, isTrue);
    expect(find.text('Set for this title'), findsOneWidget);

    await tester.tap(find.text('German'));
    await tester.pumpAndSettle();
    expect(order.codes, ['de', 'en', 'ja']);
    expect(
      tester.getTopLeft(find.text('Settings')).dy,
      greaterThan(tester.getTopLeft(find.text('Japanese')).dy),
    );

    await tester.tap(find.text('Follow Settings again'));
    await tester.pumpAndSettle();
    expect(order.codes, ['ja', 'en', 'de']);
    expect(order.own, isFalse);
    await tester.tap(find.text('Settings'));
    expect(opened, isTrue);
  });
}
