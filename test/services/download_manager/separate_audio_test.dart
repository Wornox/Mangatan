import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/services/download_manager/download_isolate_pool.dart';
import 'package:mangayomi/services/download_manager/m3u8/m3u8_downloader.dart';
import 'package:mangayomi/services/download_manager/separate_audio.dart';
import 'package:path/path.dart' as p;

const _master = '''
#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="low",NAME="Low",LANGUAGE="en",URI="low.m3u8"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="hd",NAME="English",LANGUAGE="en",URI="en.m3u8"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="hd",NAME="Japanese",LANGUAGE="ja",DEFAULT=YES,URI="ja.m3u8"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="hd",NAME="Inside",LANGUAGE="de"
#EXT-X-STREAM-INF:BANDWIDTH=100,AUDIO="low"
small.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=900,CODECS="avc1.64001f,mp4a.40.2",AUDIO="hd"
video.m3u8
''';

String _parts(List<String> names, {String? map}) => [
  '#EXTM3U',
  if (map != null) '#EXT-X-MAP:URI="$map"',
  for (final name in names) '#EXTINF:6,\n$name',
].join('\n');

List<int> _mp4(String type, String content) => [
  0,
  0,
  0,
  1,
  ...ascii.encode('$type$content'),
];

void main() {
  late Directory dir;
  late HttpServer server;
  late String host;
  final video = List.filled(188 * 4, 0)
    ..[0] = 0x47
    ..[188] = 0x47
    ..[376] = 0x47
    ..[564] = 0x47;
  final files = <String, List<int>>{
    '/master.m3u8': utf8.encode(_master),
    '/video.m3u8': utf8.encode(_parts(['v.ts'])),
    '/v.ts': video,
    '/plain.m4a': _mp4('ftyp', 'plain'),
    for (final language in ['en', 'ja']) ...{
      '/$language.m3u8': utf8.encode(
        _parts(['${language}1.html', '${language}2.html'], map: 'init'),
      ),
      '/${language}1.html': _mp4('moof', '${language}1'),
      '/${language}2.html': _mp4('moof', '${language}2'),
    },
    '/init': _mp4('ftyp', 'init'),
  };

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('separate-audio-');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    host = 'http://127.0.0.1:${server.port}';
    server.listen((request) {
      final bytes = files[request.uri.path];
      request.response
        ..statusCode = bytes == null ? 404 : 200
        // Servers often disguise the parts.
        ..headers.contentType = ContentType.html
        ..add(bytes ?? const [])
        ..close();
    });
    M3u8Downloader.httpClient = http.Client();
    DownloadIsolatePool.configureForTesting();
    await DownloadIsolatePool.instance.initialize();
  });
  tearDown(() async {
    DownloadIsolatePool.instance.dispose();
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  Future<void> download({
    String playlist = 'master.m3u8',
    List<Track> audios = const [],
    List<String> languages = const [],
  }) {
    final chapter = Chapter(mangaId: 1, name: 'Episode 1')
      ..id = 7
      ..manga.value = Manga(
        source: 's',
        author: '',
        artist: '',
        genre: const [],
        imageUrl: '',
        lang: 'en',
        link: '',
        name: 'A',
        status: Status.ongoing,
        description: '',
        sourceId: 1,
        itemType: ItemType.anime,
      );
    return M3u8Downloader(
      m3u8Url: '$host/$playlist',
      downloadDir: p.join(dir.path, 'Episode 1'),
      fileName: p.join(dir.path, 'Episode 1.mp4'),
      chapter: chapter,
      subtitles: const [],
      audios: audios,
      audioLanguages: languages,
    ).download((_) {});
  }

  List<String?> saved() =>
      savedAudioTracks(p.join(dir.path, 'Episode 1'))
          .map((track) => track.label)
          .toList();

  test('sound named in the playlist is saved whole beside the video', () async {
    await download(languages: ['en']);
    expect(File(p.join(dir.path, 'Episode 1.mp4')).readAsBytesSync(), video);
    expect(saved(), ['English']);
    expect(
      File(p.join(dir.path, 'Episode 1_audio', 'English.m4a'))
          .readAsBytesSync(),
      [..._mp4('ftyp', 'init'), ..._mp4('moof', 'en1'), ..._mp4('moof', 'en2')],
    );
    // Another version replaces it, and without a language the default stays.
    await download();
    expect(saved(), ['Japanese']);
    await download(playlist: 'video.m3u8');
    expect(saved(), isEmpty);
  });

  test('sound the source lists apart is saved too', () async {
    await download(
      playlist: 'video.m3u8',
      languages: ['ja', 'en'],
      audios: [
        Track(file: '$host/en.m3u8', label: 'English'),
        Track(file: '$host/plain.m4a', label: 'Japanese', language: 'jpn'),
        Track(file: '$host/gone.m3u8', label: 'French'),
      ],
    );
    expect(saved(), ['English', 'Japanese']);
  });

  test('missing sound fails the download before the video counts', () async {
    await expectLater(
      download(
        playlist: 'video.m3u8',
        audios: [Track(file: '$host/gone.m3u8', label: 'English')],
      ),
      throwsA(isA<M3u8DownloaderException>()),
    );
    expect(File(p.join(dir.path, 'Episode 1.mp4')).existsSync(), isFalse);
  }, timeout: const Timeout(Duration(minutes: 1)));
}
