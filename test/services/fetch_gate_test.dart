import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/fetch_gate.dart';

Source _source(int id, SourceCodeLanguage language, [String url = '']) =>
    Source(id: id, name: 'Source $id', sourceCodeUrl: url)
      ..sourceCodeLanguage = language;

void main() {
  late FetchGate gate;
  late List<int> started;
  late Map<int, Completer<int>> answers;

  setUp(() {
    gate = FetchGate();
    started = [];
    answers = {};
  });

  Future<int?> search(Source source, {bool Function()? isCancelled}) =>
      gate.run(source, () {
        started.add(source.id!);
        return (answers[source.id!] = Completer<int>()).future;
      }, isCancelled: isCancelled ?? () => false);

  test('asks every source at once, whatever the others do', () async {
    final searches = [
      for (var i = 0; i < 100; i++)
        search(_source(i, SourceCodeLanguage.mihon, 'https://repo/$i.apk')),
      for (var i = 100; i < 120; i++)
        search(_source(i, SourceCodeLanguage.javascript)),
      // Nothing says which extension these belong to.
      for (var i = 120; i < 130; i++)
        search(_source(i, SourceCodeLanguage.mihon)),
    ];
    await pumpEventQueue();
    expect(started, hasLength(130));

    // The first ones never answer, and the last one still does.
    answers[129]!.complete(7);
    expect(await searches.last, 7);
  });

  test('the languages of one extension take turns', () async {
    final failed = search(
      _source(1, SourceCodeLanguage.mihon, 'https://repo/a.apk'),
    );
    final second = search(
      _source(2, SourceCodeLanguage.mihon, 'https://repo/a.apk'),
    );
    search(_source(3, SourceCodeLanguage.mihon, 'https://repo/b.apk'));
    await pumpEventQueue();
    expect(started, unorderedEquals([1, 3]));

    answers[1]!.completeError(StateError('blocked'));
    await expectLater(failed, throwsStateError);
    await pumpEventQueue();
    expect(started, contains(2));
    answers[2]!.complete(2);
    expect(await second, 2);
  });

  test('novel sources run on as many workers as there are', () async {
    for (var i = 0; i < 6; i++) {
      unawaited(search(_source(i, SourceCodeLanguage.lnreader)));
    }
    await pumpEventQueue();
    expect(started, [0, 1, 2, 3]);
    answers[2]!.complete(0);
    await pumpEventQueue();
    expect(started, [0, 1, 2, 3, 4]);
  });

  test('a replaced search in line is skipped', () async {
    var replaced = false;
    const apk = 'https://repo/a.apk';
    search(_source(1, SourceCodeLanguage.mihon, apk));
    final old = search(
      _source(2, SourceCodeLanguage.mihon, apk),
      isCancelled: () => replaced,
    );
    search(_source(3, SourceCodeLanguage.mihon, apk));
    replaced = true;
    await pumpEventQueue();
    answers[1]!.complete(1);
    expect(await old, isNull);
    await pumpEventQueue();
    expect(started, [1, 3]);
  });
}
