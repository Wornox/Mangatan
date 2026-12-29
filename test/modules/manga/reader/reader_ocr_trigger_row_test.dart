import 'dart:io';

import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/modules/manga/reader/widgets/reader_ocr_settings_group.dart';
import 'package:mangayomi/modules/mining/widgets/reader_ocr_overlay.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

void main() {
  testWidgets('the reader sets the trigger of its manga only, and can go back '
      'to the default', (tester) async {
    final folder = Directory.systemTemp.createTempSync('ocr-trigger-row-');
    Hive.init(folder.path);
    await tester.runAsync(ReaderOcrState.initialize);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildShioriTheme(
          brightness: Brightness.dark,
          colors: FlexColor.schemesList[2].dark,
          tintSurfaces: false,
          blendLevel: 10,
          density: ShioriDensity.phone,
        ),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: ReaderOcrSettingsGroup(mangaId: 7),
          ),
        ),
      ),
    );

    // All in real time: the choice is saved to disk, from the zone of the
    // tap that opened the options.
    Future<void> choose(String option) => tester.runAsync(() async {
      await tester.tap(find.text('OCR trigger for this manga'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
    });

    await choose('Manual');
    expect(ReaderOcrState.mangaTriggers.value, {7: OcrScanTrigger.manual});
    expect(ReaderOcrState.scanTrigger.value, OcrScanTrigger.automatic);
    await choose('Default (Automatic)');
    expect(ReaderOcrState.mangaTriggers.value, isEmpty);
    await tester.runAsync(Hive.close);
  });
}
