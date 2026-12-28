import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/page.dart';
import 'package:mangayomi/services/download_manager/download_isolate_pool.dart';
import 'package:mangayomi/services/download_manager/m3u8/models/download.dart';
import 'package:mangayomi/services/download_manager/page_download_failure.dart';

const _png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

PagesFailedException _failed(int page, Object error, {bool gaveUp = false}) =>
    PagesFailedException([PageFailure(page, error)], gaveUp: gaveUp);

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('pages'));
  tearDown(() => dir.delete(recursive: true));

  PageUrl page(int number) {
    final name = '$number'.padLeft(3, '0');
    return PageUrl('https://example.com/$name', fileName: '${dir.path}/$name');
  }

  /// Downloads [count] pages and returns the last message: complete or failed.
  Future<Object?> run(int count, http.Client client, {http.Client? fallback}) {
    final port = ReceivePort();
    final done = Completer<Object?>();
    port.listen((message) {
      if (message is DownloadProgress) return;
      done.complete(message);
      port.close();
    });
    processPageDownloads(
      FileDownloadParams(
        pageUrls: [for (var i = 1; i <= count; i++) page(i)],
        concurrentDownloads: 1,
        itemType: ItemType.manga,
      ),
      port.sendPort,
      client,
      fallbackClient: fallback,
    );
    return done.future;
  }

  bool saved(int number) => File('${page(number).fileName}.png').existsSync();

  test('a missing page does not stop the pages after it', () async {
    final asked = <String>[];
    final result = await run(
      4,
      MockClient((request) async {
        asked.add(request.url.path);
        return request.url.path == '/002'
            ? http.Response('', 404)
            : http.Response.bytes(_png, 200);
      }),
    );
    expect(result, isA<PagesFailedException>());
    final failure = result! as PagesFailedException;
    expect(failure.failures.single.number, 2);
    expect(failure.toString(), 'page 2: the site answered with status 404');
    expect([1, 2, 3, 4].map(saved), [true, false, true, true]);
    // A page that does not exist is not asked for a third time.
    expect(asked.where((path) => path == '/002'), hasLength(2));
  });

  test('stops after several failures in a row', () async {
    final asked = <String>{};
    final result = await run(
      10,
      MockClient((request) async {
        asked.add(request.url.path);
        return http.Response('', 404);
      }),
    );
    expect((result! as PagesFailedException).gaveUp, isTrue);
    expect(asked, hasLength(3));
  });

  test('a page refused to one client is asked for with the other', () async {
    final result = await run(
      1,
      MockClient((_) async => http.Response('', 403)),
      fallback: MockClient((_) async => http.Response.bytes(_png, 200)),
    );
    expect(result, isA<DownloadComplete>());
    expect(saved(1), isTrue);
  });

  test('a server error or an empty answer is tried again', () async {
    var attempts = 0;
    final result = await run(
      1,
      MockClient((_) async {
        attempts++;
        if (attempts == 1) return http.Response('', 502);
        if (attempts == 2) return http.Response.bytes([], 200);
        return http.Response.bytes(_png, 200);
      }),
    );
    expect(result, isA<DownloadComplete>());
    expect(saved(1), isTrue);
  });

  test('an error document is not saved as a page', () async {
    final result = await run(
      1,
      MockClient((_) async => http.Response('<html>Blocked</html>', 200)),
    );
    expect(result, isA<PagesFailedException>());
    expect(dir.listSync(), isEmpty);
  });

  test('a novel chapter may be an HTML document', () async {
    await downloadPage(
      page(1),
      MockClient((_) async => http.Response('<html>Chapter</html>', 200)),
      itemType: ItemType.novel,
    );
    expect(dir.listSync(), hasLength(1));
  });

  test('asks for an image and keeps the headers of the page', () async {
    late Map<String, String> sent;
    await downloadPage(
      PageUrl(
        'https://example.com/1',
        fileName: '${dir.path}/001',
        headers: {'Referer': 'https://example.com/'},
      ),
      MockClient((request) async {
        sent = request.headers;
        return http.Response.bytes(_png, 200);
      }),
    );
    expect(sent['accept'], contains('image/'));
    expect(sent['referer'], 'https://example.com/');
  });

  group('last page', () {
    const gone = PageStatusException(404);

    test('counts as not provided only when refused and last', () {
      expect(_failed(27, gone).onlyLastPageRefused(27), isTrue);
      expect(
        _failed(27, const PageStatusException(403)).onlyLastPageRefused(27),
        isTrue,
      );
      expect(_failed(20, gone).onlyLastPageRefused(27), isFalse);
      expect(_failed(1, gone).onlyLastPageRefused(1), isFalse);
      expect(
        _failed(27, const PageStatusException(502)).onlyLastPageRefused(27),
        isFalse,
      );
      expect(
        _failed(27, TimeoutException('slow')).onlyLastPageRefused(27),
        isFalse,
      );
      expect(
        const PagesFailedException([
          PageFailure(26, gone),
          PageFailure(27, gone),
        ]).onlyLastPageRefused(27),
        isFalse,
      );
    });

    Future<(bool, int)> attempt(
      List<Object?> outcomes, {
      Future<bool> Function()? refresh,
    }) async {
      var downloads = 0;
      final result = await downloadPagesWithRefresh(
        download: () async {
          final outcome = outcomes[downloads++];
          if (outcome != null) throw outcome;
        },
        refresh: refresh ?? () async => true,
        pageCount: () => 27,
      );
      return (result, downloads);
    }

    test('new addresses finish a chapter whose old ones expired', () async {
      expect(
        await attempt([_failed(27, const PageStatusException(403)), null]),
        (false, 2),
      );
    });

    test('is given up only after new addresses fail too', () async {
      expect(await attempt([_failed(27, gone), _failed(27, gone)]), (true, 2));
      final first = _failed(27, gone);
      await expectLater(
        attempt([first], refresh: () async => throw StateError('offline')),
        throwsA(same(first)),
      );
      await expectLater(
        attempt([first], refresh: () async => false),
        throwsA(same(first)),
      );
    });

    test('a page missing further in still fails the download', () async {
      final second = _failed(5, gone);
      await expectLater(
        attempt([_failed(5, gone), second]),
        throwsA(same(second)),
      );
    });
  });
}
