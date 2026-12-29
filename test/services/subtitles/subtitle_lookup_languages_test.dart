import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mangayomi/modules/more/settings/player/player_subtitle_screen.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:mangayomi/services/subtitles/subtitle_lookup_languages.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const japanese = SubtitleLookupLanguage.japanese;
  const chinese = SubtitleLookupLanguage.chinese;
  const korean = SubtitleLookupLanguage.korean;
  const english = SubtitleLookupLanguage.english;
  const other = SubtitleLookupLanguage.other;

  test('the writing decides the language before the track name', () {
    expect(subtitleLookupLanguage('いやはや'), japanese);
    expect(subtitleLookupLanguage('いやはや', track: 'English'), japanese);
    expect(subtitleLookupLanguage('안녕'), korean);
    expect(subtitleLookupLanguage("This time... it's truly the end."), english);
    expect(subtitleLookupLanguage('OK!', track: 'ja'), english);
    expect(subtitleLookupLanguage('Привет'), other);
  });

  test('the track name settles what the writing leaves open', () {
    expect(subtitleLookupLanguage('天才'), japanese);
    expect(subtitleLookupLanguage('天才', track: 'zh-CN'), chinese);
    expect(subtitleLookupLanguage('Bonjour', track: 'fr'), other);
    expect(
      subtitleLookupLanguage('Hello', track: 'eng Full subtitles'),
      english,
    );
    expect(subtitleLookupLanguage('Hello', track: 'Track 2'), english);
  });

  test('every language but English is on by default', () {
    expect(
      SubtitleLookupLanguage.values.toSet().difference(
        defaultSubtitleLookupLanguages,
      ),
      {english},
    );
  });

  testWidgets('the settings switch a language on and off, and keep it', (
    tester,
  ) async {
    final folder = Directory.systemTemp.createTempSync('subtitle_languages');
    await tester.runAsync(() async {
      Hive.init(folder.path);
      expect(await MiningPreferences.getSubtitleLookupLanguages(), isNull);
    });
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SubtitleLookupLanguagePicker())),
    );
    bool isOn(String label) => tester
        .widget<FilterChip>(find.widgetWithText(FilterChip, label))
        .selected;
    expect(isOn('Japanese'), isTrue);
    expect(isOn('English'), isFalse);

    await tester.runAsync(() async {
      await tester.tap(find.text('English'));
      await tester.tap(find.text('Japanese'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    expect(isOn('Japanese'), isFalse);
    expect(isOn('English'), isTrue);
    await tester.runAsync(() async {
      expect(await MiningPreferences.getSubtitleLookupLanguages(), [
        'chinese',
        'korean',
        'english',
        'other',
      ]);
      await Hive.close();
      folder.deleteSync(recursive: true);
    });
  });
}
