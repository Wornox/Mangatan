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
import 'package:mangayomi/modules/mining/widgets/dictionary_lookup_popup.dart';
import 'package:mangayomi/modules/mining/widgets/reader_ocr_overlay.dart';
import 'package:mangayomi/services/hoshidicts/hoshidicts_backend.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:mangayomi/services/mining/ocr_models.dart';
import 'package:mangayomi/src/rust/api/hoshidicts.dart';
import 'package:mangayomi/src/rust/api/hoshidicts/native.dart';
import 'package:mangayomi/src/rust/frb_generated.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

const _center = OcrTextBlock(
  xmin: 0.4,
  ymin: 0.45,
  xmax: 0.6,
  ymax: 0.55,
  lines: ['食べた'],
  language: 'ja',
);

/// In the top band, where two of the reader's tap zones overlap.
const _top = OcrTextBlock(
  xmin: 0.4,
  ymin: 0.02,
  xmax: 0.6,
  ymax: 0.12,
  lines: ['食べた'],
  language: 'ja',
);

const _centerText = Offset(350, 300);
const _topText = Offset(350, 42);

/// The popup needs a web view, which a test has only on Linux, where it falls
/// back to Flutter widgets.
final _linux = TargetPlatformVariant.only(TargetPlatform.linux);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  late Directory support;
  late _FakeRustApi rust;
  String? clipboard;
  var copies = 0;
  var turnedPages = 0;

  setUpAll(() async {
    support = await Directory.systemTemp.createTemp('ocr-touch-');
    Hive.init(support.path);
    final dictionary = Directory(p.join(support.path, 'dictionaries', 'Test'));
    await dictionary.create(recursive: true);
    await File(p.join(dictionary.path, 'index.json')).writeAsString('{}');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, (_) async => support.path);
    rust = _FakeRustApi();
    RustLib.initMock(api: rust);
  });
  tearDownAll(() async {
    HoshidictsLookupBackend.instance.clearSession();
    RustLib.dispose();
    await Hive.close();
    await support.delete(recursive: true);
  });

  /// Lets lookups, which read files and preferences, run for real.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  /// Taps in real time, so that what the tap starts can finish.
  Future<void> tap(
    WidgetTester tester,
    Offset position, {
    PointerDeviceKind kind = PointerDeviceKind.touch,
  }) async {
    await tester.runAsync(() => tester.tapAt(position, kind: kind));
    await settle(tester);
  }

  Future<void> pumpReader(WidgetTester tester) async {
    clipboard = null;
    copies = 0;
    turnedPages = 0;
    rust.empty = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
          copies++;
        }
        return null;
      },
    );
    await tester.runAsync(ReaderOcrState.initialize);
    final imageKey = GlobalKey();
    final controller = ReaderOcrController(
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
    )..setBlocks(const [_center, _top]);
    addTearDown(() {
      DictionaryLookupPopup.dismissActive();
      controller.dispose();
      ReaderOcrState.lookupOnHover.value = false;
      ReaderLookupTriggerState.trigger.value =
          DictionaryLookupTrigger.leftClick;
    });
    void turn() => turnedPages++;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        builder: BotToastInit(),
        navigatorObservers: [
          BotToastNavigatorObserver(),
          DictionaryPopupDismissNavigatorObserver(),
        ],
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

  final setups = <String, VoidCallback>{
    'with the default settings': () {},
    'with lookup on hover on': () => ReaderOcrState.lookupOnHover.value = true,
    'with lookup on Shift': () =>
        ReaderLookupTriggerState.trigger.value = DictionaryLookupTrigger.shift,
    'with lookup on the middle button': () =>
        ReaderLookupTriggerState.trigger.value =
            DictionaryLookupTrigger.middleClick,
  };

  // One test, because the dictionary backend is shared and queues its work: a
  // read left over from an ended test would hold up the next one for ever.
  testWidgets('a finger tap copies and looks up, whatever the mouse does', (
    tester,
  ) async {
    await pumpReader(tester);
    for (final MapEntry(key: name, value: configure) in setups.entries) {
      for (final (where, position) in [
        ('mid-page', _centerText),
        ('at the top', _topText),
      ]) {
        final reason = '$where $name';
        ReaderOcrState.lookupOnHover.value = false;
        ReaderLookupTriggerState.trigger.value =
            DictionaryLookupTrigger.leftClick;
        configure();
        clipboard = null;
        copies = 0;
        await tap(tester, position);
        expect(clipboard, '食べた', reason: reason);
        expect(copies, 1, reason: reason);
        expect(DictionaryLookupPopup.isActive, isTrue, reason: reason);

        // The same character again closes it, and copies nothing.
        await tap(tester, position);
        expect(DictionaryLookupPopup.isActive, isFalse, reason: reason);
        expect(copies, 1, reason: reason);
        expect(turnedPages, 0, reason: reason);
      }
    }

    // The popup can switch to the whole sentence, word by word, and back.
    // There is no network here, so the translation itself only offers a retry.
    ReaderOcrState.lookupOnHover.value = false;
    ReaderLookupTriggerState.trigger.value = DictionaryLookupTrigger.leftClick;
    await tap(tester, _centerText);
    // In this small window the "Copied" message covers the button at first.
    BotToast.cleanAll();
    await settle(tester);
    await tester.runAsync(
      () => tester.tap(find.text('Translate whole sentence')),
    );
    await settle(tester);
    expect(find.text('Word by word', skipOffstage: false), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(DictionaryLookupPopup.isActive, isTrue);
    await tester.runAsync(() => tester.tap(find.text('Back to the word')));
    await settle(tester);
    expect(find.text('Word by word'), findsNothing);
    expect(DictionaryLookupPopup.isActive, isTrue);
    await tap(tester, _centerText);
    expect(DictionaryLookupPopup.isActive, isFalse);

    // Japanese text can be translated under an English profile too: a source
    // marked as English needs one before its pages are read at all.
    await tester.runAsync(() => MiningPreferences.setDictionaryLanguage('en'));
    await tap(tester, _centerText);
    expect(DictionaryLookupPopup.isActive, isTrue);
    expect(find.text('Translate whole sentence'), findsOneWidget);
    await tap(tester, _centerText);
    await tester.runAsync(() => MiningPreferences.setDictionaryLanguage('ja'));

    // With lookup on hover, a mouse click only copies.
    copies = 0;
    ReaderOcrState.lookupOnHover.value = true;
    await tap(tester, _centerText, kind: PointerDeviceKind.mouse);
    expect(copies, 1);
    expect(DictionaryLookupPopup.isActive, isFalse);

    // A word that no dictionary has says so.
    copies = 0;
    rust.empty = true;
    await tester.runAsync(
      () async => HoshidictsLookupBackend.instance.clearSession(),
    );
    await tap(tester, _centerText);
    expect(copies, 1);
    expect(DictionaryLookupPopup.isActive, isFalse);
    expect(find.textContaining('No dictionary results'), findsOneWidget);

    await tester.pump(const Duration(seconds: 6));
    await settle(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 6));
  }, variant: _linux);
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

class _FakeSession implements HoshiLookupSession {
  @override
  bool isDisposed = false;

  @override
  void dispose() => isDisposed = true;
}

class _FakeRustApi implements RustLibApi {
  bool empty = false;

  @override
  Future<HoshiLookupSession> crateApiHoshidictsNativeCreateLookupSession() =>
      Future.value(_FakeSession());

  @override
  Future<void> crateApiHoshidictsNativeRebuildQuery({
    required HoshiLookupSession session,
    required List<String> termPaths,
    required List<String> freqPaths,
    required List<String> pitchPaths,
  }) async {}

  @override
  Future<List<HoshiLookupResult>> crateApiHoshidictsNativeLookup({
    required HoshiLookupSession session,
    required String text,
    required int maxResults,
    required BigInt scanLength,
  }) async => [
    if (!empty)
      HoshiLookupResult(
        matched: text,
        deinflected: text,
        trace: const [],
        preprocessorSteps: 0,
        term: HoshiTermResult(
          expression: text,
          reading: '',
          rules: '',
          score: 1,
          glossaries: const [],
          frequencies: const [],
          pitches: const [],
        ),
      ),
  ];

  @override
  Future<List<HoshiDictionaryStyle>> crateApiHoshidictsNativeGetStyles({
    required HoshiLookupSession session,
  }) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}
