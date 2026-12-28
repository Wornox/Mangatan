import 'dart:io';

import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/modules/anime/utils/audio_track_label.dart';
import 'package:mangayomi/services/download_manager/m3u8/m3u8_downloader.dart';
import 'package:path/path.dart' as p;

/// Some streams hold only the picture and offer the sound apart. A download
/// keeps that sound beside the video, in this folder.
Directory separateAudioDirectory(String chapterDirectory) =>
    Directory('${chapterDirectory}_audio');

/// The separate audio tracks a master playlist names for the variant that
/// [selectM3u8VariantUrl] picks, the default one first. A track without an
/// address is inside the video.
List<Track> playlistAudioTracks(String playlistUrl, String body) {
  final lines = body.split('\n').map((line) => line.trim()).toList();
  final variant = selectM3u8VariantUrl(playlistUrl, body);
  if (variant == null) return const [];
  String? group;
  String? pending;
  for (final line in lines) {
    if (line.toUpperCase().startsWith('#EXT-X-STREAM-INF:')) {
      pending = _attribute(line, 'AUDIO');
    } else if (line.isNotEmpty && !line.startsWith('#')) {
      if (resolveM3u8Reference(playlistUrl, line) == variant) group = pending;
      pending = null;
    }
  }
  if (group == null) return const [];
  final tracks = <Track>[];
  for (final line in lines) {
    if (!line.toUpperCase().startsWith('#EXT-X-MEDIA:') ||
        _attribute(line, 'TYPE')?.toUpperCase() != 'AUDIO' ||
        _attribute(line, 'GROUP-ID') != group) {
      continue;
    }
    final uri = _attribute(line, 'URI');
    if (uri == null || uri.isEmpty) continue;
    final language = _attribute(line, 'LANGUAGE');
    final track = Track(
      file: resolveM3u8Reference(playlistUrl, uri),
      label: _attribute(line, 'NAME') ?? language,
      language: language,
    );
    _attribute(line, 'DEFAULT')?.toUpperCase() == 'YES'
        ? tracks.insert(0, track)
        : tracks.add(track);
  }
  return tracks;
}

String? _attribute(String line, String name) {
  final match = RegExp(
    '(?:[:,]|^)\\s*$name=(?:"([^"]*)"|([^,]*))',
    caseSensitive: false,
  ).firstMatch(line);
  return match?.group(1) ?? match?.group(2);
}

/// The tracks worth saving: those in the title's languages, or else the first,
/// which is the one that plays.
List<Track> audioTracksToSave(List<Track> tracks, List<String> languages) {
  final usable = <String, Track>{
    for (final track in tracks.reversed)
      if (track.file?.trim().isNotEmpty == true) track.file!.trim(): track,
  }.values.toList().reversed.toList();
  final wanted = [
    for (final language in languages)
      ...usable.where(
        (track) =>
            audioTrackLanguagesMatch(track.language, language) ||
            audioTrackLanguagesMatch(track.label, language),
      ),
  ];
  return wanted.isEmpty ? usable.take(1).toList() : wanted.toSet().toList();
}

/// File names for [tracks], in their order. The name carries the language, by
/// which the player picks one.
Map<String, Track> separateAudioFiles(List<Track> tracks) {
  final files = <String, Track>{};
  for (final track in tracks) {
    final language = languageNameOf(track.language ?? '');
    final label = language.isNotEmpty ? language : track.label ?? '';
    final base = label.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ').trim();
    final name = base.isEmpty ? 'Audio' : base;
    var candidate = '$name.m4a';
    for (var i = 2; files.containsKey(candidate); i++) {
      candidate = '$name ($i).m4a';
    }
    files[candidate] = track;
  }
  return files;
}

/// The saved sound of a downloaded episode.
List<Track> savedAudioTracks(String chapterDirectory) {
  final directory = separateAudioDirectory(chapterDirectory);
  if (!directory.existsSync()) return const [];
  final tracks = <Track>[
    for (final file in directory.listSync().whereType<File>())
      if (p.extension(file.path) == '.m4a' && file.lengthSync() > 0)
        Track(
          file: file.uri.toString(),
          label: p.basenameWithoutExtension(file.path),
        ),
  ];
  return tracks..sort((a, b) => a.label!.compareTo(b.label!));
}
