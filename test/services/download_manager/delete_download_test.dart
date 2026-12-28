import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/services/download_manager/delete_download.dart';
import 'package:mangayomi/services/download_manager/m3u8/m3u8_downloader.dart';
import 'package:path/path.dart' as p;

void main() {
  test('deleting an episode leaves nothing of it and all of the others', () {
    final dir = Directory.systemTemp.createTempSync('delete-download-');
    addTearDown(() => dir.deleteSync(recursive: true));
    void file(String path) => File(p.join(dir.path, path))
      ..createSync(recursive: true)
      ..writeAsStringSync('x');

    const kept = [
      'Episode 19  End.mp4',
      'Episode 19_ End_subtitles/English.srt',
      'cover.jpg',
    ];
    kept.forEach(file);
    final otherParts = m3u8TempDirectoryName('https://a/1', chapterId: 91);
    file('$otherParts/1.ts');
    file('Episode 9  End.mp4');
    file('Episode 9  End.mp4.part');
    file('Episode 9_ End_subtitles/English.srt');
    file('Episode 9_ End_audio/English.m4a');
    file('Episode 9  End_subtitles/English.srt');
    file('${m3u8TempDirectoryName('https://a/1', chapterId: 9)}/1.ts');

    deleteDownloadLeftovers(
      dir,
      baseNames: ['Episode 9  End', 'Episode 9_ End'],
      chapterId: 9,
    );

    final left = dir
        .listSync(recursive: true)
        .whereType<File>()
        .map((f) => p.split(p.relative(f.path, from: dir.path)).join('/'))
        .toSet();
    expect(left, {...kept, '$otherParts/1.ts'});
  });
}
