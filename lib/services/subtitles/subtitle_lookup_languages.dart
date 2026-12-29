import 'package:flutter/foundation.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';

/// The subtitle languages the dictionary popup can be switched on for.
enum SubtitleLookupLanguage {
  japanese('Japanese'),
  chinese('Chinese'),
  korean('Korean'),
  english('English'),
  other('Other languages');

  const SubtitleLookupLanguage(this.label);

  final String label;
}

/// On for everything but English, whose words a Japanese dictionary answers
/// with letters of the alphabet.
const defaultSubtitleLookupLanguages = {
  SubtitleLookupLanguage.japanese,
  SubtitleLookupLanguage.chinese,
  SubtitleLookupLanguage.korean,
  SubtitleLookupLanguage.other,
};

final _kana = RegExp(r'[ぁ-ゖァ-ヺ]');
final _hangul = RegExp(r'\p{Script=Hangul}', unicode: true);
final _han = RegExp(r'\p{Script=Han}', unicode: true);
final _otherScript = RegExp(r'(?!\p{Script=Latin})\p{L}', unicode: true);

final _trackNames = {
  SubtitleLookupLanguage.japanese: RegExp(
    r'\b(ja|jpn?|japanese)\b|日本語',
    caseSensitive: false,
  ),
  SubtitleLookupLanguage.chinese: RegExp(
    r'\b(zh|zho|chi|cmn|chinese)\b|中文|[简簡繁]',
    caseSensitive: false,
  ),
  SubtitleLookupLanguage.korean: RegExp(
    r'\b(ko|kor|korean)\b|한국어',
    caseSensitive: false,
  ),
  SubtitleLookupLanguage.english: RegExp(
    r'\b(en|eng|english)\b',
    caseSensitive: false,
  ),
};

/// The language [text] of a subtitle is in.
///
/// The writing decides first, as sources often name a track wrongly or not at
/// all. [track], the track's language or title, settles what it leaves open.
SubtitleLookupLanguage subtitleLookupLanguage(String text, {String? track}) {
  if (_kana.hasMatch(text)) return SubtitleLookupLanguage.japanese;
  if (_hangul.hasMatch(text)) return SubtitleLookupLanguage.korean;
  final name = track?.trim() ?? '';
  final named = _trackNames.entries
      .where((entry) => entry.value.hasMatch(name))
      .firstOrNull
      ?.key;
  if (_han.hasMatch(text)) {
    return named == SubtitleLookupLanguage.chinese
        ? SubtitleLookupLanguage.chinese
        : SubtitleLookupLanguage.japanese;
  }
  if (_otherScript.hasMatch(text)) return SubtitleLookupLanguage.other;
  // Latin letters: a line such as "OK!" in a Japanese track is English too.
  return named == null && name.isNotEmpty && !_unnamed.hasMatch(name)
      ? SubtitleLookupLanguage.other
      : SubtitleLookupLanguage.english;
}

/// Track names that say nothing about the language.
final _unnamed = RegExp(
  r'^(und|unknown|auto|default|sub(title)?s?|track)?[\s\d#]*$',
  caseSensitive: false,
);

/// The languages switched on, shared by the player and its settings.
class SubtitleLookupLanguageState {
  SubtitleLookupLanguageState._();

  static final enabled = ValueNotifier<Set<SubtitleLookupLanguage>>(
    defaultSubtitleLookupLanguages,
  );
  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized) return;
    final stored = await MiningPreferences.getSubtitleLookupLanguages();
    // A choice made while the stored one was loading is newer; keep it.
    if (_initialized) return;
    _initialized = true;
    if (stored == null) return;
    enabled.value = {
      for (final language in SubtitleLookupLanguage.values)
        if (stored.contains(language.name)) language,
    };
  }

  static Future<void> set(SubtitleLookupLanguage language, bool on) async {
    _initialized = true;
    enabled.value = {
      for (final other in SubtitleLookupLanguage.values)
        if (other == language ? on : enabled.value.contains(other)) other,
    };
    await MiningPreferences.setSubtitleLookupLanguages([
      for (final language in enabled.value) language.name,
    ]);
  }
}
