import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/modules/anime/utils/language_order.dart';
import 'package:mangayomi/modules/anime/utils/stream_choice.dart';
import 'package:mangayomi/services/download_manager/m3u8/m3u8_downloader.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/services/http/rhttp/src/model/settings.dart';

/// Reads a text file, or null when it cannot be had.
typedef FetchText = Future<String?> Function(
  String url,
  Map<String, String>? headers,
);

/// Sources give a Dub no subtitles, or only those of its signs and songs. This
/// finds the full ones in [language] on the Sub of the same episode.
///
/// Null when the stream needs none, or when both versions are not known to be
/// equally long: with another cut, the lines would come at the wrong time.
Future<Track?> subtitlesForDub(
  Video dub,
  List<Video> videos,
  String language, {
  FetchText fetch = _fetchText,
  Duration? length,
}) async {
  if (streamAudioAmong(dub, videos) != StreamAudio.dub) return null;
  final own = subtitleFor(dub.subtitles ?? const [], [language]);
  final server = streamServerOf(dub.quality);
  final donors = <String, (Video, Track)>{};
  for (final sameServer in [true, false]) {
    for (final video in streamsWithAudio(videos, StreamAudio.sub)) {
      if ((streamServerOf(video.quality) == server) != sameServer) continue;
      final track = subtitleFor(video.subtitles ?? const [], [language]);
      final file = track?.file ?? '';
      if (file.isNotEmpty) donors.putIfAbsent(file, () => (video, track!));
    }
  }
  if (donors.isEmpty) return null;
  final ownLines = own == null ? 0 : await _lines(own, dub, fetch);
  length ??= await _playlistLength(dub, fetch);
  if (length == null) return null;
  for (final (video, track) in donors.values.take(3)) {
    final lines = await _lines(track, video, fetch);
    if (lines == 0) continue;
    if (ownLines * 2 >= lines) return null;
    final other = await _playlistLength(video, fetch);
    if (other == null || (other - length).abs() > _tolerance) continue;
    final label = track.label ?? languageLabel(language);
    return Track(
      file: track.file,
      label: '$label$fromSubSuffix',
      language: track.language ?? label,
    );
  }
  return null;
}

const _tolerance = Duration(seconds: 2);

Future<int> _lines(Track track, Video video, FetchText fetch) async {
  final file = track.file ?? '';
  final text = file.startsWith('http')
      ? await fetch(file, video.headers)
      : file;
  return RegExp(
    r'-->|^Dialogue:',
    multiLine: true,
  ).allMatches(text ?? '').length;
}

/// How long an HLS stream is. Null for other kinds, whose length is only known
/// once they play.
Future<Duration?> _playlistLength(Video video, FetchText fetch) async {
  if (!'${video.url} ${video.originalUrl}'.toLowerCase().contains('m3u8')) {
    return null;
  }
  var url = video.url;
  for (var depth = 0; depth < 5; depth++) {
    final body = await fetch(url, video.headers);
    if (body == null) return null;
    final variant = selectM3u8VariantUrl(url, body);
    if (variant != null) {
      url = variant;
      continue;
    }
    var seconds = 0.0;
    for (final part in RegExp(r'#EXTINF:\s*([\d.]+)').allMatches(body)) {
      seconds += double.tryParse(part[1]!) ?? 0;
    }
    return seconds == 0
        ? null
        : Duration(milliseconds: (seconds * 1000).round());
  }
  return null;
}

final _client = MClient.httpClient(
  settings: const ClientSettings(
    throwOnStatusCode: false,
    tlsSettings: TlsSettings(verifyCertificates: false),
  ),
);

Future<String?> _fetchText(String url, Map<String, String>? headers) async {
  try {
    final response = await _client
        .get(Uri.parse(url), headers: headers)
        .timeout(const Duration(seconds: 15));
    return response.statusCode == 200 ? response.body : null;
  } catch (_) {
    return null;
  }
}
