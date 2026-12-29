import 'dart:io';

import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/modules/anime/utils/language_order.dart';
import 'package:mangayomi/services/mining/jimaku_service.dart';
import 'package:path/path.dart' as p;

/// Ends the name of a subtitle saved from Jimaku, so that the player can tell
/// it from the source's own.
const jimakuSidecarTag = ' (Jimaku)';

final _tagged = RegExp('${RegExp.escape(jimakuSidecarTag)}(\\.\\w+)?\$');

/// The subtitle a downloaded episode starts with. A Jimaku file is picked only
/// when Japanese is the chosen language; it never replaces another choice.
Track? startingSubtitle(List<Track> tracks, List<String> order) {
  final japanese = subtitleSpeaks(
    Track(label: 'Japanese', language: 'ja'),
    order.first,
  );
  final usable = japanese
      ? tracks
      : tracks.where((t) => !_tagged.hasMatch(t.label ?? '')).toList();
  return subtitleFor(usable, order) ?? usable.firstOrNull;
}

/// The same persistent sidecar directory read by getVideoList for offline video.
Future<List<File>> downloadJimakuSidecars({
  required JimakuSubtitleService service,
  required String apiKey,
  required JimakuMediaGuess guess,
  required String chapterDirectory,
}) async {
  // Without an episode match, the API can return an entire series archive.
  if (apiKey.trim().isEmpty ||
      guess.title.trim().isEmpty ||
      guess.episode == null) {
    return [];
  }
  final files = await service.findMatchingFiles(apiKey: apiKey, guess: guess);
  final saved = await service.downloadFiles(
    apiKey: apiKey,
    files: files,
    outputDirectory: Directory('${chapterDirectory}_subtitles'),
  );
  return [
    for (final file in saved)
      await file.rename(
        '${p.withoutExtension(file.path)}$jimakuSidecarTag'
        '${p.extension(file.path)}',
      ),
  ];
}
