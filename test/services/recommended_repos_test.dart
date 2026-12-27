import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/services/recommended_repos.dart';

void main() {
  final bundled = File('assets/recommended_repos.json').readAsStringSync();

  test('the bundled list offers only working repositories', () {
    for (final (type, index) in [
      (ItemType.manga, 'index.json'),
      (ItemType.anime, 'anime_index.json'),
      (ItemType.novel, 'novel_index.json'),
    ]) {
      final repos = parseRecommendedRepos(bundled, type);
      expect(repos.map((r) => r.name), ['mangayomi-forked', 'Mallyd11']);
      expect(repos.every((r) => r.url.endsWith('/main/$index')), isTrue);
    }
  });

  test('an address that is not https is never offered', () {
    expect(
      parseRecommendedRepos(
        '{"manga":[{"name":"a","url":"http://a.test/index.json","status":"working"}]}',
        ItemType.manga,
      ),
      isEmpty,
    );
  });

  test('the live list wins, and the bundled one covers its failures', () async {
    const live =
        '{"manga":[{"name":"new","url":"https://new.test/index.json","status":"working"}]}';
    Future<List<String>> load(Future<String> Function() fetchLive) async => [
      for (final repo in await loadRecommendedRepos(
        ItemType.manga,
        fetchLive: fetchLive,
        readBundled: () async => bundled,
      ))
        repo.name,
    ];

    expect(await load(() async => live), ['new']);
    const fallback = ['mangayomi-forked', 'Mallyd11'];
    expect(await load(() async => throw StateError('HTTP 404')), fallback);
    expect(await load(() async => '<html>'), fallback);
    expect(await load(() async => '{}'), fallback);
  });
}
