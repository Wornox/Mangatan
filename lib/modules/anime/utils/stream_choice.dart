import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/modules/anime/utils/language_order.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:mangayomi/services/reading_profiles.dart';
import 'package:mangayomi/utils/language.dart';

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

/// Which languages a title prefers, first one first. [own] is false while the
/// title follows the order in Settings.
class LanguageOrder {
  const LanguageOrder(this.codes, {this.own = false});

  final List<String> codes;
  final bool own;

  LanguageOrder first(String code) =>
      LanguageOrder([code, ...codes.where((c) => c != code)], own: true);
}

/// How one title is streamed and downloaded: its language orders and mirror.
/// An empty order or no server leaves it to the source's order.
class StreamChoice {
  const StreamChoice({
    this.audio = const LanguageOrder([]),
    this.subtitles = const LanguageOrder([]),
    this.server,
  });

  final LanguageOrder audio;
  final LanguageOrder subtitles;
  final String? server;

  static ReadingProfile _profile(int mangaId) =>
      ReadingProfile.series('player', mangaId);

  /// The order in Settings > Player > Audio > Preferred languages.
  static List<String> audioDefaults() => parseLanguageOrder(
    settingsRepository.currentOrNull?.audioPreferredLanguages ?? '',
  );

  /// The default subtitle language, then the other preferred languages.
  static List<String> subtitleDefaults() => parseLanguageOrder(
    [
      settingsRepository.currentOrNull?.defaultSubtitleLang?.languageCode ??
          'en',
      ...audioDefaults(),
    ].join(','),
  );

  static StreamChoice of(int? mangaId) {
    LanguageOrder order(String key, List<String> defaults) {
      final own = mangaId == null
          ? const <String>[]
          : _profile(mangaId)
                .get<List>(key, const [])
                .whereType<String>()
                .toList();
      return own.isEmpty
          ? LanguageOrder(defaults)
          : LanguageOrder(own, own: true);
    }

    final server = mangaId == null ? '' : _profile(mangaId).get('server', '');
    return StreamChoice(
      audio: order('audioOrder', audioDefaults()),
      subtitles: order('subtitleOrder', subtitleDefaults()),
      server: server.isEmpty ? null : server,
    );
  }

  StreamChoice copyWith({LanguageOrder? audio, LanguageOrder? subtitles}) =>
      StreamChoice(
        audio: audio ?? this.audio,
        subtitles: subtitles ?? this.subtitles,
        server: server,
      );

  StreamChoice withServer(String? server) =>
      StreamChoice(audio: audio, subtitles: subtitles, server: server);

  Future<void> save(int? mangaId) async {
    if (mangaId == null) return;
    final profile = _profile(mangaId);
    await profile.set('audioOrder', audio.own ? audio.codes : null);
    await profile.set('subtitleOrder', subtitles.own ? subtitles.codes : null);
    await profile.set('server', server);
  }

  /// This choice with the audio of [video] first, for a stream picked in the
  /// player. Unchanged when the source names no versions.
  StreamChoice preferring(Video video, List<Video> videos) {
    final version = streamAudioAmong(video, videos);
    return version == null ? this : _leading(version, video);
  }

  /// A stream picked in the player before the title had its own order counts
  /// as that order, whatever Settings says.
  StreamChoice withPicked(String picked) => switch (streamAudioOf(picked)) {
    final version? when !audio.own => _leading(version, Video('', picked, '')),
    _ => this,
  };

  StreamChoice _leading(StreamAudio version, Video video) => copyWith(
    audio: audio.first(
      version == StreamAudio.dub
          ? _dubLanguage(video)
          : audio.codes.where(_originals.contains).firstOrNull ?? 'ja',
    ),
  );

  /// The first language of the order that [videos] offer.
  String? languageIn(List<Video> videos) => audio.codes
      .where((code) => videos.any((v) => _speaks(v, videos, code)))
      .firstOrNull;

  /// The [videos] in the best language on offer. All of them when none of the
  /// languages is, so there is always something to play.
  List<Video> inLanguage(List<Video> videos) {
    final code = languageIn(videos);
    if (code == null) return videos;
    return videos.where((v) => _speaks(v, videos, code)).toList();
  }

  /// Narrows [videos] to this choice. What is not on offer is ignored.
  List<Video> narrow(List<Video> videos) {
    final result = inLanguage(videos);
    final wanted = server?.toLowerCase();
    if (wanted == null) return result;
    final mirror = result
        .where((v) => streamServerOf(v.quality).toLowerCase() == wanted)
        .toList();
    return mirror.isEmpty ? result : mirror;
  }
}

/// A Sub has the original audio, which sources do not name. Anime is made in
/// these languages.
const _originals = {'ja', 'zh', 'ko'};

/// The language of a dub: English, unless the label names another one.
String _dubLanguage(Video video) {
  final label = video.quality.toLowerCase();
  for (final entry in languagesMapEnglish.entries) {
    if (entry.value.length != 2 || entry.value == 'en') continue;
    if (RegExp('\\b${RegExp.escape(entry.key.toLowerCase())}\\b')
        .hasMatch(label)) {
      return entry.value;
    }
  }
  return 'en';
}

bool _speaks(Video video, List<Video> videos, String code) =>
    switch (streamAudioAmong(video, videos)) {
      null => false,
      StreamAudio.sub => _originals.contains(code),
      StreamAudio.dub => _dubLanguage(video) == code,
    };

/// The [videos] with the same audio as [video], itself included.
List<Video> streamsLike(Video video, List<Video> videos) {
  final audio = streamAudioAmong(video, videos);
  return streamsWithAudio(videos, audio)
      .where(
        (v) =>
            audio != StreamAudio.dub || _dubLanguage(v) == _dubLanguage(video),
      )
      .toList();
}

/// The last stream picked in the player per title, kept for this run.
final Map<int, String> sessionStreamPreferences = {};

/// Drops the stream picked in the player, so that the title follows
/// Settings and the source's order again.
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
