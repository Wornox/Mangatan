import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/modules/anime/utils/dub_subtitles.dart';
import 'package:mangayomi/modules/anime/utils/language_order.dart';

String _srt(int cues) =>
    [for (var i = 0; i < cues; i++) '$i\n00:00:01,000 --> 00:00:02,000\nx\n']
        .join('\n');

String _playlist(List<double> parts) =>
    '#EXTM3U\n${parts.map((s) => '#EXTINF:$s,\npart.ts').join('\n')}';

void main() {
  Video stream(String version, {String? subtitle}) => Video(
    'https://x/$version.m3u8',
    '1080p - Zoko [$version]',
    '',
    subtitles: [
      if (subtitle != null)
        Track(file: 'https://x/$subtitle', label: 'English'),
    ],
  );
  final sub = stream('Sub', subtitle: 'full.srt');

  Future<Track?> borrow(
    Video dub, {
    double dubLength = 1420,
    int own = 33,
    Video? from,
  }) {
    final files = {
      'https://x/Sub.m3u8':
          '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nmedia.m3u8',
      'https://x/media.m3u8': _playlist([1000, 420.5]),
      'https://x/Dub.m3u8': _playlist([dubLength]),
      'https://x/full.srt': _srt(318),
      'https://x/songs.srt': _srt(own),
    };
    return subtitlesForDub(
      dub,
      [from ?? sub, dub],
      'English',
      fetch: (url, _) async => files[url],
    );
  }

  test('a Dub without dialogue uses the subtitles of an equal Sub', () async {
    for (final dub in [stream('Dub'), stream('Dub', subtitle: 'songs.srt')]) {
      final track = await borrow(dub);
      expect(track?.file, 'https://x/full.srt');
      expect(track?.label, 'English (from Sub)');
    }
  });

  test('nothing is borrowed when the timing would be off or unknown', () async {
    expect(await borrow(stream('Dub'), dubLength: 1330), isNull);
    final file = Video('https://x/a.mp4', '1080p - Zoko [Dub]', '');
    expect(await borrow(file), isNull);
  });

  test('a Dub with full subtitles, and a Sub, keep their own', () async {
    expect(
      await borrow(stream('Dub', subtitle: 'songs.srt'), own: 300),
      isNull,
    );
    expect(await borrow(sub), isNull);
    expect(await borrow(stream('Dub'), from: stream('Sub')), isNull);
  });

  test('picks subtitles by the order, dialogue before songs', () {
    Track t(String label, [String? language]) =>
        Track(file: label, label: label, language: language);
    String? pick(List<Track> tracks, List<String> order) =>
        subtitleFor(tracks, order)?.label;
    expect(
      pick([t('Japanese'), t('English - Signs'), t('English')], ['en', 'ja']),
      'English',
    );
    expect(pick([t('Full', 'eng'), t('Magyar', 'hu')], ['hu', 'en']), 'Magyar');
    expect(
      pick([t('English'), t('English (from Sub)')], ['English']),
      'English (from Sub)',
    );
    expect(pick([t('French')], ['en']), isNull);
  });
}
