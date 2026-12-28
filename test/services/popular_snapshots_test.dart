import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/eval/model/m_pages.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/popular_snapshots.dart';

void main() {
  late Directory directory;
  PopularSnapshots open() =>
      PopularSnapshots(directory: () async => Directory('${directory.path}/p'));

  setUp(() => directory = Directory.systemTemp.createTempSync('popular'));
  tearDown(() => directory.deleteSync(recursive: true));

  final source = Source(id: 7, name: 'Seven', lang: 'en');
  MPages page(String name) => MPages(
    hasNextPage: true,
    list: [
      MManga(
        name: name,
        link: '/one',
        imageUrl: 'https://img/1.png',
        genre: ['Drama'],
        status: Status.completed,
        animeFetchType: 1,
        seasonNumber: 2,
      ),
    ],
  );

  test('a saved list is there after a restart, per source', () async {
    await open().save(source, page('One'));
    final loaded = (await open().load(source))!;
    final title = loaded.list.single;
    expect(loaded.hasNextPage, isTrue);
    expect(title.name, 'One');
    expect(title.link, '/one');
    expect(title.imageUrl, 'https://img/1.png');
    expect(title.genre, ['Drama']);
    expect(title.status, Status.completed);
    expect(title.animeFetchType, 1);
    expect(title.seasonNumber, 2);
    expect(await open().load(Source(id: 8, name: 'Eight')), isNull);
  });

  test('an empty page does not replace a list, a new one does', () async {
    final snapshots = open();
    await snapshots.save(source, page('One'));
    await snapshots.save(source, MPages(list: []));
    expect((await snapshots.load(source))!.list.single.name, 'One');
    await snapshots.save(source, page('Two'));
    expect((await snapshots.load(source))!.list.single.name, 'Two');
  });

  test('a damaged file counts as missing', () async {
    final snapshots = open();
    await snapshots.save(source, page('One'));
    File('${directory.path}/p/7.json').writeAsStringSync('{"titles": [');
    expect(await snapshots.load(source), isNull);
  });

  test('saving forgets an earlier failure', () async {
    final snapshots = open()..noteMiss(source, const PopularFailed('down'));
    expect(snapshots.missOf(source), isA<PopularFailed>());
    await snapshots.save(source, page('One'));
    expect(snapshots.missOf(source), isNull);
  });

  test('without a folder nothing is saved and nothing breaks', () async {
    final snapshots = PopularSnapshots(
      directory: () async => throw const FileSystemException('none'),
    );
    await snapshots.save(source, page('One'));
    expect(await snapshots.load(source), isNull);
  });
}
