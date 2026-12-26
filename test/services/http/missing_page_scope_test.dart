import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:http_interceptor/http_interceptor.dart';
import 'package:mangayomi/services/http/missing_page_scope.dart';

void main() {
  const chapter = '/manga/mr_zombie/c001/1.html';
  const page = 'http://site.test$chapter';

  Future<http.Response> Function(String) answering(Map<String, int> statuses) {
    final client = InterceptedClient.build(
      client: MockClient(
        (request) async => http.Response(
          '',
          statuses[request.url.toString()] ?? 200,
          request: request,
        ),
      ),
      interceptors: [MissingPageInterceptor()],
    );
    return (url) => client.get(Uri.parse(url));
  }

  for (final status in [HttpStatus.notFound, HttpStatus.gone]) {
    test('an extension that fails on a $status page reports it', () {
      final get = answering({page: status});
      expect(
        MissingPageScope(chapter).run(() async {
          await get(page);
          return [<String>[].first];
        }, isEmpty: (pages) => pages.isEmpty),
        throwsA(
          isA<PageRemovedException>()
              .having((e) => e.statusCode, 'statusCode', status)
              .having((e) => e.url.toString(), 'url', page),
        ),
      );
    });
  }

  test('finding no pages on a missing page reports it too', () {
    final get = answering({page: 404});
    expect(
      MissingPageScope(page).run(() async {
        await get(page);
        return <String>[];
      }, isEmpty: (pages) => pages.isEmpty),
      throwsA(isA<PageRemovedException>()),
    );
  });

  test('pages found elsewhere are used', () async {
    final get = answering({page: 404});
    final pages = await MissingPageScope(chapter).run(() async {
      await get(page);
      return ['image'];
    }, isEmpty: (pages) => pages.isEmpty);
    expect(pages, ['image']);
  });

  test('another missing file does not count', () {
    final get = answering({'http://site.test/cover.jpg': 404});
    expect(
      MissingPageScope(chapter).run(() async {
        await get(page);
        await get('http://site.test/cover.jpg');
        return [<String>[].first];
      }, isEmpty: (pages) => pages.isEmpty),
      throwsStateError,
    );
  });

  test('an ordinary failure keeps its own error', () {
    final get = answering({page: 503});
    expect(
      MissingPageScope(chapter).run(() async {
        await get(page);
        return [<String>[].first];
      }, isEmpty: (pages) => pages.isEmpty),
      throwsStateError,
    );
  });
}
