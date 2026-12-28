import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/modules/anime/utils/stream_choice.dart';

Video preferredVideoStream(List<Video> videos, String preference) {
  if (videos.isEmpty) {
    throw StateError('Cannot select from an empty video list');
  }
  final target = _StreamLabel.parse(preference);
  if (target.normalized.isEmpty) return videos.first;
  var best = videos.first;
  var bestScore = -1 << 30;
  for (final video in videos) {
    final candidate = _StreamLabel.parse(video.quality);
    final score = candidate.scoreAgainst(target);
    if (score > bestScore) {
      best = video;
      bestScore = score;
    }
  }
  return best;
}

class _StreamLabel {
  const _StreamLabel({
    required this.normalized,
    required this.server,
    required this.variant,
    required this.audio,
    required this.resolution,
  });

  factory _StreamLabel.parse(String value) {
    final normalized = value
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final parts = normalized
        .split(RegExp(r'\s*-\s*'))
        .where((part) => part.isNotEmpty)
        .toList();
    final resolutionMatch = RegExp(r'(\d{3,4})\s*p\b').firstMatch(normalized);
    final variant = parts.firstWhere(
      (part) => const {'sub', 'hsub', 'dub', 'raw'}.contains(part),
      orElse: () => '',
    );
    return _StreamLabel(
      normalized: normalized,
      server: streamServerOf(value).toLowerCase(),
      variant: variant,
      audio: streamAudioOf(value),
      resolution: int.tryParse(resolutionMatch?.group(1) ?? ''),
    );
  }

  final String normalized;
  final String server;
  final String variant;
  final StreamAudio? audio;
  final int? resolution;

  int scoreAgainst(_StreamLabel target) {
    if (normalized == target.normalized) return 100000;
    var score = 0;
    // Another mirror of the same version beats the same mirror's other one.
    if (audio != null && audio == target.audio) score += 2000;
    if (server.isNotEmpty && server == target.server) score += 1000;
    if (variant.isNotEmpty && variant == target.variant) score += 500;
    if (resolution != null && target.resolution != null) {
      final difference = (resolution! - target.resolution!).abs();
      score += difference == 0
          ? 250
          : (200 - difference).clamp(-500, 200).toInt();
    }
    return score;
  }
}

/// The streams a download may use, best first. A stream that fails is replaced
/// by another mirror of the same version only, so a Sub download never turns
/// into a Dub. Empty when the version picked for the title is not on offer.
List<Video> downloadStreams(
  List<Video> videos, {
  String preference = '',
  StreamChoice choice = const StreamChoice(),
}) {
  final wanted = streamsWithAudio(videos, choice.audio);
  if (wanted.isEmpty) return const [];
  final first = preferredVideoStream(choice.narrow(wanted), preference);
  return [
    first,
    ...streamsWithAudio(
      videos,
      streamAudioAmong(first, videos),
    ).where((video) => video.url != first.url),
  ];
}

/// Only compare advertised rates. A label without a rate carries no estimate.
int? streamBitrateKbps(String label) {
  final match = RegExp(
    r'(\d+(?:\.\d+)?)\s*([mk])(?:bps|b/s|bit/s)',
    caseSensitive: false,
  ).firstMatch(label);
  if (match == null) return null;
  return (double.parse(match[1]!) * (match[2]!.toLowerCase() == 'm' ? 1000 : 1))
      .round();
}

Video chooseStream(
  List<Video> videos, {
  String preference = '',
  int height = 0,
  int limit = 0,
  StreamChoice choice = const StreamChoice(),
}) {
  videos = choice.narrow(videos);
  final available = videos.where((v) {
    final rate = streamBitrateKbps(v.quality);
    return limit <= 0 || rate == null || rate <= limit;
  }).toList();
  if (available.isEmpty) {
    return videos.reduce(
      (a, b) => streamBitrateKbps(a.quality)! <= streamBitrateKbps(b.quality)!
          ? a
          : b,
    );
  }
  if (height <= 0) return preferredVideoStream(available, preference);
  final sizes =
      available
          .map((v) => _StreamLabel.parse(v.quality).resolution)
          .whereType<int>()
          .toSet()
          .toList()
        ..sort();
  if (sizes.isEmpty) return preferredVideoStream(available, preference);
  final best = sizes.lastWhere(
    (size) => size <= height,
    orElse: () => sizes.first,
  );
  return preferredVideoStream(
    available
        .where((v) => _StreamLabel.parse(v.quality).resolution == best)
        .toList(),
    preference,
  );
}

/// One attempt per distinct URL. A manual selection starts a new cycle.
class StreamRecovery {
  final Set<String> _failed = {};
  void reset() => _failed.clear();

  /// Stays in the version that failed: a broken Sub never turns into a Dub.
  Video? next(List<Video> videos, Video failed, {int limit = 0}) {
    _failed.add(failed.url);
    final options = streamsWithAudio(videos, streamAudioAmong(failed, videos))
        .where((video) => video.url.isNotEmpty && !_failed.contains(video.url))
        .toList();
    if (options.isEmpty) return null;
    final current = _StreamLabel.parse(failed.quality);
    final alternatives = options
        .where((v) => _StreamLabel.parse(v.quality).server != current.server)
        .toList();
    return chooseStream(
      alternatives.isEmpty ? options : alternatives,
      preference: failed.quality,
      height: current.resolution ?? 0,
      limit: limit,
    );
  }
}

bool recoverableStreamError(String text) =>
    !RegExp(
      'subtitle|sub-add|audio (?:track|device)|font|shader',
      caseSensitive: false,
    ).hasMatch(text) &&
    RegExp(
      'http|network|timed? ?out|connection|open|failed to load|demux|stream error|unsupported format|invalid data|read error|I/O error',
      caseSensitive: false,
    ).hasMatch(text);
