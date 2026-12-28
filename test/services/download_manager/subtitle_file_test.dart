import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/services/download_manager/subtitle_file.dart';

void main() {
  late Directory dir;
  late File file;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('subtitle-file-');
    file = File('${dir.path}/Episode 9_subtitles/English.srt');
  });
  tearDown(() => dir.delete(recursive: true));

  test('a new download replaces the subtitle of an earlier one', () async {
    expect(await saveSubtitleFile(file, () async => 'dub'.codeUnits), isTrue);
    expect(await saveSubtitleFile(file, () async => 'sub'.codeUnits), isTrue);
    expect(await file.readAsString(), 'sub');
    expect(file.parent.listSync(), hasLength(1));
  });

  test('a failed attempt leaves no empty subtitle behind', () async {
    expect(await saveSubtitleFile(file, () async => null), isFalse);
    expect(await file.exists(), isFalse);
    await expectLater(
      saveSubtitleFile(file, () async => throw const SocketException('x')),
      throwsA(isA<SocketException>()),
    );
    expect(await file.exists(), isFalse);

    // An empty one from an older version goes; a good one stays.
    await file.create(recursive: true);
    expect(await saveSubtitleFile(file, () async => null), isFalse);
    expect(await file.exists(), isFalse);
    await saveSubtitleFile(file, () async => 'sub'.codeUnits);
    await saveSubtitleFile(file, () async => null);
    expect(await file.readAsString(), 'sub');
  });
}
