import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/modules/anime/utils/audio_track_label.dart';
import 'package:mangayomi/utils/language.dart';

/// The codes in a comma-separated list such as "ja, en", without repeats.
/// "jp" is a common slip for "ja".
List<String> parseLanguageOrder(String text) => {
  for (final part in text.split(','))
    if (part.trim().toLowerCase() case final code when code.isNotEmpty)
      code == 'jp' ? 'ja' : code,
}.toList();

String languageLabel(String code) => completeLanguageNameEnglish(code);

/// Marks a subtitle that comes from the Sub stream of a Dub episode. It is
/// part of the file name of a downloaded one.
const fromSubSuffix = ' (from Sub)';

String _plain(String? label) =>
    (label ?? '').replaceFirst(fromSubSuffix, '').trim();

bool subtitleSpeaks(Track track, String language) {
  final wanted = _plain(language);
  final label = _plain(track.label);
  if (label == wanted || track.language == wanted) return true;
  return audioTrackLanguagesMatch(track.language, wanted) ||
      audioTrackLanguagesMatch(label, wanted) ||
      RegExp(
        '^\\W*${RegExp.escape(languageLabel(wanted))}\\b',
        caseSensitive: false,
      ).hasMatch(label);
}

final _partial = RegExp(r'\b(?:signs?|songs?|forced)\b', caseSensitive: false);

/// The best of [tracks] in the first language of [order] that has any.
Track? subtitleFor(Iterable<Track> tracks, List<String> order) {
  int score(Track track, String language) {
    final label = track.label ?? '';
    return (label.endsWith(fromSubSuffix) ? 4 : 0) +
        (_partial.hasMatch(label) ? 0 : 2) +
        (_plain(label) == languageLabel(language) ? 1 : 0);
  }

  for (final language in order) {
    final matching = tracks.where((t) => subtitleSpeaks(t, language));
    if (matching.isEmpty) continue;
    return matching.reduce(
      (a, b) => score(b, language) > score(a, language) ? b : a,
    );
  }
  return null;
}
