import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:mangayomi/services/reading_profiles.dart';

/// Which version of an episode a stream holds. Most anime sources offer the
/// two as separate streams, so the audio cannot be changed inside one.
enum StreamAudio {
  sub('Sub', 'Original audio with subtitles'),
  dub('Dub', 'Dubbed audio');

  const StreamAudio(this.label, this.description);
  final String label;
  final String description;
}

final _dub = RegExp(
  r'(?:\b(?:eng(?:lish)?)[\s-]+)?\b(?:dub(?:bed)?)\b',
  caseSensitive: false,
);
final _sub = RegExp(
  r'(?:\b(?:eng(?:lish)?|jpn?|japanese)[\s-]+)?'
  r'\b(?:(?:[sh]|soft|hard|multi)[\s-]?)?sub(?:bed|s|title[sd]?)?\b|\braw\b',
  caseSensitive: false,
);
final _details = RegExp(
  r'\b\d{3,4}\s*p(?:\d{2})?\b|\b\d{3,4}\s*x\s*\d{3,4}\b|'
  r'\b\d+(?:\.\d+)?\s*(?:[kmg]b?(?:ps|/s|it/s)|[kmg]i?b)\b',
  caseSensitive: false,
);

/// The version a source's label names, or null when it names none or both.
StreamAudio? streamAudioOf(String label) {
  final dub = _dub.hasMatch(label);
  final sub = _sub.hasMatch(label);
  if (dub == sub) return null;
  return dub ? StreamAudio.dub : StreamAudio.sub;
}

/// The mirror's name in a source's label: what is left without the version,
/// the resolution and the bitrate. Empty when the label names no mirror.
String streamServerOf(String label) {
  final parts = label
      // Added by the app to tell equal labels apart.
      .replaceFirst(RegExp(r'\s*\(\d+\)$'), '')
      .replaceAll(_details, ' ')
      .replaceAll(_dub, ' ')
      .replaceAll(_sub, ' ')
      .replaceAll(RegExp(r'\(\s*\)|\[\s*\]'), ' ')
      .split(RegExp(r'\s+-\s*|\s*-\s+|[|:·•,]'));
  for (final part in parts) {
    final name = part
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[\s\-–()\[\]]+|[\s\-–(\[]+$'), '');
    if (name.isNotEmpty && name.toLowerCase() != 'default') return name;
  }
  return '';
}

/// The version [video] holds, judged among the [videos] offered with it: a
/// source that marks only its dubs leaves the original unmarked.
StreamAudio? streamAudioAmong(Video video, List<Video> videos) =>
    streamAudioOf(video.quality) ??
    (videos.any((v) => streamAudioOf(v.quality) == StreamAudio.dub) &&
            !_dub.hasMatch(video.quality)
        ? StreamAudio.sub
        : null);

/// The versions [videos] offer, in a fixed order.
List<StreamAudio> streamAudiosIn(List<Video> videos) {
  final found = {for (final v in videos) streamAudioAmong(v, videos)};
  return StreamAudio.values.where(found.contains).toList();
}

List<String> streamServersIn(List<Video> videos) {
  final names = <String, String>{};
  for (final video in videos) {
    final name = streamServerOf(video.quality);
    if (name.isNotEmpty) names.putIfAbsent(name.toLowerCase(), () => name);
  }
  return names.values.toList();
}

/// The [videos] in [audio]. All of them when the source marks no versions,
/// and none when it does but has no such version.
List<Video> streamsWithAudio(List<Video> videos, StreamAudio? audio) {
  if (audio == null || streamAudiosIn(videos).isEmpty) return videos;
  return videos.where((v) => streamAudioAmong(v, videos) == audio).toList();
}

/// What the user picked for one title. Null leaves it to the source's order.
class StreamChoice {
  const StreamChoice({this.audio, this.server});

  final StreamAudio? audio;
  final String? server;

  static ReadingProfile _profile(int mangaId) =>
      ReadingProfile.series('player', mangaId);

  static StreamChoice of(int? mangaId) {
    if (mangaId == null) return const StreamChoice();
    final profile = _profile(mangaId);
    final server = profile.get('server', '');
    return StreamChoice(
      audio: StreamAudio.values.asNameMap()[profile.get('version', '')],
      server: server.isEmpty ? null : server,
    );
  }

  Future<void> save(int? mangaId) async {
    if (mangaId == null) return;
    final profile = _profile(mangaId);
    await profile.set('version', audio?.name);
    await profile.set('server', server);
  }

  /// Narrows [videos] to this choice. What is not on offer is ignored, so
  /// there is always something to play.
  List<Video> narrow(List<Video> videos) {
    var result = streamsWithAudio(videos, audio);
    if (result.isEmpty) result = videos;
    final wanted = server?.toLowerCase();
    if (wanted == null) return result;
    final mirror = result
        .where((v) => streamServerOf(v.quality).toLowerCase() == wanted)
        .toList();
    return mirror.isEmpty ? result : mirror;
  }
}

/// The last stream picked in the player per title, kept for this run.
final Map<int, String> sessionStreamPreferences = {};

/// Drops the stream picked in the player, so "Auto" means the source's order
/// again.
Future<void> forgetPickedStream(int mangaId) async {
  sessionStreamPreferences.remove(mangaId);
  await MiningPreferences.setVideoStreamPreference(mangaId, '');
}

/// The mirrors seen for a title, for choosing one without loading an episode.
List<String> knownStreamServers(int mangaId) => ReadingProfile.series(
  'player',
  mangaId,
).get<List>('servers', const []).whereType<String>().toList();

Future<void> rememberStreamServers(int? mangaId, List<Video> videos) async {
  if (mangaId == null) return;
  final known = knownStreamServers(mangaId);
  final lower = known.map((name) => name.toLowerCase()).toSet();
  final added = streamServersIn(videos)
      .where((name) => !lower.contains(name.toLowerCase()))
      .toList();
  if (added.isEmpty) return;
  await ReadingProfile.series(
    'player',
    mangaId,
  ).set('servers', [...known, ...added]);
}
