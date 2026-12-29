// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:io';

import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/download.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/models/update.dart';
import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/modules/manga/download/providers/download_provider.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi/services/download_manager/download_isolate_pool.dart';
import 'package:mangayomi/services/download_manager/m3u8/m3u8_downloader.dart';
import 'package:mangayomi/services/get_video_list.dart';
import 'package:mangayomi/utils/extensions/chapter_extensions.dart';
import 'package:mangayomi/utils/headers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
  @override
  Future<String?> getTemporaryPath() async => path;
}

T? tryOrNull<T>(T Function() body) {
  try {
    return body();
  } catch (_) {
    return null;
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null;
    await Isar.initializeIsarCore(download: true);
  });

  late Directory root;
  late Directory title;
  late Isar db;

  Future<void> setUpFiles() async {
    root = await Directory.systemTemp.createTemp('cancel-download-');
    addTearDown(() => root.delete(recursive: true));
    final previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Paths(root.path);
    addTearDown(() => PathProviderPlatform.instance = previous);
    Hive.init(p.join(root.path, 'hive'));
    addTearDown(Hive.close);
    db = await Isar.open(
      [
        MangaSchema,
        ChapterSchema,
        DownloadSchema,
        SettingsSchema,
        SourceSchema,
        UpdateSchema,
      ],
      directory: root.path,
      name: 'cancel_download',
    );
    app.isar = db;
    addTearDown(() => db.close(deleteFromDisk: true));
    title = Directory(
      p.join(root.path, 'Mangayomi', 'downloads', 'Anime', 'test (EN)', 'Show'),
    );
    for (final name in [
      'Episode 1.mp4',
      'Episode 1_subtitles/English.srt',
      'Episode 1_audio/English.m4a',
      'Episode 12.mp4',
      'cover.jpg',
    ]) {
      File(p.join(title.path, name))
        ..createSync(recursive: true)
        ..writeAsStringSync('x');
    }
  }

  Chapter episode({Download? download}) {
    final manga = Manga(
      id: 1,
      name: 'Show',
      source: 'test',
      sourceId: 1,
      lang: 'en',
      itemType: ItemType.anime,
      favorite: true,
      genre: [],
      author: '',
      artist: '',
      description: '',
      link: '/work',
      status: Status.ongoing,
      imageUrl: '',
    );
    final chapter = Chapter(id: 1, mangaId: 1, name: 'Episode 1', url: '/1')
      ..manga.value = manga;
    db.writeTxnSync(() {
      db.settings.putSync(Settings()..downloadLocation = root.path);
      db.mangas.putSync(manga);
      db.chapters.putSync(chapter);
      chapter.manga.saveSync();
      if (download != null) db.downloads.putSync(download);
    });
    return chapter;
  }

  Set<String> left() => title
      .listSync(recursive: true)
      .whereType<File>()
      .map((f) => p.split(p.relative(f.path, from: title.path)).join('/'))
      .toSet();

  Download record({int succeeded = 0, bool done = false}) => Download(
    id: 1,
    total: 100,
    succeeded: succeeded,
    failed: 0,
    isDownload: done,
    isStartDownload: true,
  );

  Future<void> run(WidgetTester tester, Future<void> Function() body) async {
    await tester.pumpWidget(
      MaterialApp(builder: BotToastInit(), home: const SizedBox()),
    );
    await tester.runAsync(body);
    BotToast.cleanAll();
    await tester.pumpAndSettle();
  }

  testWidgets('cancelling an episode deletes what was saved of it', (
    tester,
  ) async {
    await run(tester, () async {
      await setUpFiles();
      await episode(download: record(succeeded: 99)).cancelDownloads(1);
      expect(left(), {'Episode 12.mp4', 'cover.jpg'});
      expect(db.downloads.getSync(1), isNull);
    });
  });

  testWidgets('cancelling one that never started touches no file', (
    tester,
  ) async {
    await run(tester, () async {
      await setUpFiles();
      final before = left();
      await episode(download: record()).cancelDownloads(1);
      expect(left(), before);
    });
  });

  testWidgets('a new download clears a lost one, not a finished one', (
    tester,
  ) async {
    await run(tester, () async {
      await setUpFiles();
      final before = left();
      final chapter = episode(download: record(succeeded: 100, done: true));
      await chapter.clearLostEpisode(title);
      expect(left(), before);
      db.writeTxnSync(() => db.downloads.putSync(record()));
      await chapter.clearLostEpisode(title);
      expect(left(), {'Episode 12.mp4', 'cover.jpg'});
    });
  });

  testWidgets('a running download that is cancelled leaves no file', (
    tester,
  ) async {
    await run(tester, () async {
      await setUpFiles();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const connectivity = MethodChannel(
        'dev.fluttercommunity.plus/connectivity',
      );
      messenger.setMockMethodCallHandler(connectivity, (_) async => ['wifi']);
      addTearDown(() => messenger.setMockMethodCallHandler(connectivity, null));
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final requested = Completer<void>();
      server.listen((request) {
        // Never answered: the download is under way until it is cancelled.
        if (!requested.isCompleted) requested.complete();
      });
      DownloadIsolatePool.configureForTesting();
      addTearDown(() => DownloadIsolatePool.instance.dispose());
      final url = 'http://127.0.0.1:${server.port}/video.mp4';
      final container = ProviderContainer(
        overrides: [
          headersProvider.overrideWith((ref, args) => {}),
          getVideoListProvider.overrideWith(
            (ref, args) async =>
                ([Video(url, '1080p', url)], false, <String>[], null),
          ),
        ],
      );
      addTearDown(container.dispose);
      final chapter = episode();
      final download = container.read(
        downloadChapterProvider(chapter: chapter).future,
      );
      await requested.future.timeout(const Duration(seconds: 15));
      // The old files went before the new download began.
      expect(left(), isNot(contains('Episode 1_audio/English.m4a')));
      // As if the last part had just been joined.
      for (final name in ['Episode 1.mp4', 'Episode 1_subtitles/English.srt']) {
        File(p.join(title.path, name))
          ..createSync(recursive: true)
          ..writeAsStringSync('new');
      }
      await chapter.cancelDownloads(1);
      await download.timeout(const Duration(seconds: 15));
      await dbWriteQueue.run(() {});
      expect(left().where((f) => f.startsWith('Episode 1')), {
        'Episode 12.mp4',
      });
      expect(db.downloads.getSync(1), isNull);
    });
  });

  // Cancels while the server is asked for [at] and tells what it was asked
  // for afterwards.
  Future<List<String>> cancelHls(String at, {bool midway = false}) async {
    await setUpFiles();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const connectivity = MethodChannel(
      'dev.fluttercommunity.plus/connectivity',
    );
    messenger.setMockMethodCallHandler(connectivity, (_) async => ['wifi']);
    addTearDown(() => messenger.setMockMethodCallHandler(connectivity, null));
    final client = M3u8Downloader.httpClient;
    M3u8Downloader.httpClient = http.Client();
    addTearDown(() => M3u8Downloader.httpClient = client);
    DownloadIsolatePool.configureForTesting();
    addTearDown(() => DownloadIsolatePool.instance.dispose());

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final asked = <String>[];
    final reached = Completer<void>();
    final cancelled = Completer<void>();
    final part = [0, 0, 0, 24, ...'ftypisom'.codeUnits, ...List.filled(999, 1)];
    server.listen((request) async {
      final path = request.uri.path;
      asked.add(path);
      if (path == at) {
        if (midway) {
          request.response.contentLength = part.length * 2;
          request.response.add(part);
          await request.response.flush();
          // Time to reach the file.
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
        if (!reached.isCompleted) reached.complete();
        await cancelled.future;
      }
      final response = request.response;
      try {
        if (path == '/master.m3u8') {
          response.write(
            '#EXTM3U\n'
            '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="Japanese",'
            'LANGUAGE="ja",URI="/audio.m3u8"\n'
            '#EXT-X-STREAM-INF:BANDWIDTH=1,AUDIO="a"\n/video.m3u8\n',
          );
        } else if (path.endsWith('.m3u8')) {
          final name = path.replaceAll('.m3u8', '');
          response.write(
            '#EXTM3U\n'
            '${[for (var i = 0; i < 40; i++) '#EXTINF:1,\n$name-$i.m4s'].join('\n')}'
            '\n#EXT-X-ENDLIST\n',
          );
        } else {
          response.add(part);
        }
        await response.close();
      } catch (_) {
        // The client went away.
      }
    });
    final base = 'http://127.0.0.1:${server.port}';
    final container = ProviderContainer(
      overrides: [
        headersProvider.overrideWith((ref, args) => {}),
        getVideoListProvider.overrideWith(
          (ref, args) async => (
            [
              Video('$base/master.m3u8', 'One', '$base/master.m3u8'),
              Video('$base/other.m3u8', 'Two', '$base/other.m3u8'),
            ],
            false,
            <String>[],
            null,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    final chapter = episode();
    final download = container.read(
      downloadChapterProvider(chapter: chapter).future,
    );
    await reached.future.timeout(const Duration(seconds: 15));
    if (midway) {
      expect(
        title.listSync(recursive: true).map((e) => p.extension(e.path)),
        contains('.part'),
      );
    }
    final cancel = chapter.cancelDownloads(1);
    final before = asked.length;
    await cancel;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (!midway) cancelled.complete();
    await download.timeout(const Duration(seconds: 20));
    await dbWriteQueue.run(() {});
    expect(db.downloads.getSync(1), isNull);
    // Windows does not delete a file that is still open.
    if (Platform.isLinux) {
      final open = [
        for (final link in Directory('/proc/self/fd').listSync())
          if (link is Link) tryOrNull(() => link.targetSync()) ?? '',
      ];
      expect(open.where((path) => path.contains(title.path)), isEmpty);
    }
    if (midway) cancelled.complete();
    final after = asked.sublist(before);
    expect(title.listSync().map((e) => p.basename(e.path)).toSet(), {
      'Episode 12.mp4',
      'cover.jpg',
      'metadata.json',
    }, reason: 'asked for after the cancel: $after');
    return after;
  }

  for (final at in ['/audio-20.m4s', '/video-20.m4s']) {
    testWidgets('a stream cancelled halfway $at closes its files', (
      tester,
    ) async {
      await run(tester, () => cancelHls(at, midway: true));
    });
  }

  for (final at in [
    '/master.m3u8',
    '/audio-20.m4s',
    '/video.m3u8',
    '/video-20.m4s',
  ]) {
    testWidgets('a stream cancelled at $at stops there', (tester) async {
      await run(tester, () async {
        // At most what was already on its way: requests, not a whole stream.
        expect(await cancelHls(at), hasLength(lessThan(5)));
      });
    });
  }
}
