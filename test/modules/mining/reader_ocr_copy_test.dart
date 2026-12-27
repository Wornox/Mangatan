import 'dart:io';

import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mangayomi/core/navigation/app_navigator.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/modules/manga/reader/u_chap_data_preload.dart';
import 'package:mangayomi/modules/manga/reader/widgets/reader_gesture_handler.dart';
import 'package:mangayomi/modules/mining/reader_lookup_trigger.dart';
import 'package:mangayomi/modules/mining/widgets/reader_ocr_overlay.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:mangayomi/services/mining/ocr_models.dart';
import 'package:material_ui/material_ui.dart';

/// Punctuation only, so a tap on it copies without a dictionary popup, whose
/// web view a widget test cannot show.
const _block = OcrTextBlock(
  xmin: 0.25,
  ymin: 0.4,
  xmax: 0.75,
  ymax: 0.6,
  lines: ['「…', '！？」'],
  language: 'ja',
);

void main() {
  late Directory hive;
  late ReaderOcrController controller;
  String? clipboard;
  var turnedPages = 0;

  setUpAll(() async {
    hive = await Directory.systemTemp.createTemp('ocr-copy-');
    Hive.init(hive.path);
  });
  tearDownAll(() async {
    await Hive.close();
    await hive.delete(recursive: true);
  });

  Future<void> pumpReader(WidgetTester tester) async {
    clipboard = null;
    turnedPages = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await tester.runAsync(ReaderOcrState.initialize);
    final imageKey = GlobalKey();
    controller = ReaderOcrController(
      UChapDataPreload(
        null,
        null,
        null,
        null,
        null,
        null,
        null,
        null, //
        isTransitionPage: true,
      ),
      imageKey: imageKey,
    )..setBlocks(const [_block]);
    addTearDown(controller.dispose);
    addTearDown(() {
      ReaderOcrState.lookupOnHover.value = false;
      ReaderLookupTriggerState.trigger.value =
          DictionaryLookupTrigger.leftClick;
    });
    void turn() => turnedPages++;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        builder: BotToastInit(),
        navigatorObservers: [BotToastNavigatorObserver()],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(key: imageKey, painter: _OcrPainter(controller)),
            ReaderGestureHandler(
              usePageTapZones: true,
              isRTL: false,
              hasImageError: false,
              isContinuousMode: false,
              onToggleUI: turn,
              onPreviousPage: turn,
              onNextPage: turn,
            ),
          ],
        ),
      ),
    );
  }

  /// Lets the toast finish, so that no timer outlives the test.
  Future<void> finish(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  }

  const onText = Offset(400, 300);
  const offText = Offset(400, 100);

  for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.mouse]) {
    testWidgets('a ${kind.name} tap on text copies it and says so', (
      tester,
    ) async {
      await pumpReader(tester);
      await tester.tapAt(onText, kind: kind);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(clipboard, '「…！？」');
      expect(find.text('Copied'), findsOneWidget);
      expect(turnedPages, 0);
      await finish(tester);
    });
  }

  testWidgets('a tap beside the text still turns the page', (tester) async {
    await pumpReader(tester);
    await tester.tapAt(offText);
    await tester.pump();
    expect(clipboard, isNull);
    expect(turnedPages, 1);
  });

  testWidgets('swipes, long presses and two fingers do not copy', (
    tester,
  ) async {
    await pumpReader(tester);

    final swipe = await tester.startGesture(onText - const Offset(100, 0));
    await swipe.moveTo(onText);
    await swipe.up();
    final back = await tester.startGesture(onText);
    await back.moveTo(onText + const Offset(0, 80));
    await back.moveTo(onText);
    await back.up();
    expect(clipboard, isNull);

    final press = await tester.startGesture(onText);
    await tester.pump(const Duration(milliseconds: 800));
    await press.up(timeStamp: const Duration(milliseconds: 800));
    expect(clipboard, isNull);

    final first = await tester.startGesture(onText, pointer: 20);
    final second = await tester.startGesture(
      onText + const Offset(60, 0),
      pointer: 21,
    );
    await second.up();
    await first.up();
    expect(clipboard, isNull);

    // Afterwards a plain tap works again.
    await tester.tapAt(onText);
    await tester.pump();
    expect(clipboard, isNotNull);
    await finish(tester);
  });

  testWidgets('a click copies with lookup on hover or on another button', (
    tester,
  ) async {
    await pumpReader(tester);
    ReaderOcrState.lookupOnHover.value = true;
    await tester.tapAt(onText, kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(clipboard, isNotNull);

    ReaderOcrState.lookupOnHover.value = false;
    ReaderLookupTriggerState.trigger.value =
        DictionaryLookupTrigger.middleClick;
    clipboard = null;
    await tester.tapAt(onText, kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(clipboard, isNotNull);
    expect(turnedPages, 0);
    await finish(tester);
  });

  testWidgets('nothing is copied while the OCR text is off', (tester) async {
    await pumpReader(tester);
    ReaderOcrState.enabled.value = false;
    addTearDown(() => ReaderOcrState.enabled.value = true);
    await tester.tapAt(onText);
    await tester.pump();
    expect(clipboard, isNull);
    expect(turnedPages, 1);
  });
}

class _OcrPainter extends CustomPainter {
  _OcrPainter(this.controller) : super(repaint: controller);

  final ReaderOcrController controller;

  @override
  void paint(Canvas canvas, Size size) =>
      controller.paint(canvas, Offset.zero & size);

  @override
  bool shouldRepaint(_OcrPainter oldDelegate) => true;
}
