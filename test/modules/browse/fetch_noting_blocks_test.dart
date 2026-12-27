import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/eval/model/m_pages.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/browse/global_search/blocked_source.dart';

/// Which errors a search tries once more.
void main() {
  final source = Source(baseUrl: 'https://site.test');
  final found = MPages(
    list: [MManga(name: 'Found', link: '/x')],
  );

  Future<({int asked, int forgotten, Object? error})> failingWith(
    Object error, {
    required int times,
  }) async {
    var asked = 0;
    var forgotten = 0;
    Object? thrown;
    try {
      await fetchNotingBlocks(
        source,
        () async => ++asked <= times ? throw error : found,
        beforeRetry: () => forgotten++,
        retryDelay: Duration.zero,
      );
    } catch (e) {
      thrown = e;
    }
    return (asked: asked, forgotten: forgotten, error: thrown);
  }

  test('a broken connection is tried once more', () async {
    const dropped = '[RhttpConnectionException] Connection error.';
    expect(await failingWith(dropped, times: 1), (
      asked: 2,
      forgotten: 1,
      error: null,
    ));
    expect(await failingWith(dropped, times: 9), (
      asked: 2,
      forgotten: 1,
      error: dropped,
    ));
  });

  test('another error is not', () async {
    const broken = 'TypeError: cannot read property';
    expect(await failingWith(broken, times: 9), (
      asked: 1,
      forgotten: 0,
      error: broken,
    ));
  });
}
