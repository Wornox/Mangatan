import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/modules/anime/utils/language_order.dart';
import 'package:mangayomi/modules/anime/utils/stream_choice.dart';
import 'package:mangayomi/modules/anime/utils/video_stream_preference.dart';
import 'package:mangayomi/services/reading_profiles.dart';

Video _v(String label) => Video(label, label, label);

StreamChoice _order(List<String> codes, {String? server, bool own = true}) =>
    StreamChoice(
      audio: LanguageOrder(codes, own: own),
      server: server,
    );

void main() {
  final aniwave = [
    for (final version in ['Sub', 'Dub'])
      for (final server in ['ZokoAnime', 'ZokoStream'])
        for (final size in [1080, 720]) _v('${size}p - $server [$version]'),
  ];

  test('reads version and mirror from the labels sources use', () {
    const labels = {
      '1080p - ZokoAnime [Sub]': (StreamAudio.sub, 'ZokoAnime'),
      '360p - ZokoAnime [Dub]': (StreamAudio.dub, 'ZokoAnime'),
      'VidPlay-1 - Sub - 1080p': (StreamAudio.sub, 'VidPlay-1'),
      'HD-2 - DUB - 720p (2)': (StreamAudio.dub, 'HD-2'),
      'Kiwi H-Sub 1080p 3.5 Mbps': (StreamAudio.sub, 'Kiwi'),
      'Filemoon:720p English Dub': (StreamAudio.dub, 'Filemoon'),
      'Doodstream': (null, 'Doodstream'),
      'Subsplease 1080p': (null, 'Subsplease'),
      '1080p': (null, ''),
      'Default': (null, ''),
    };
    for (final MapEntry(key: label, value: expected) in labels.entries) {
      expect(
        (streamAudioOf(label), streamServerOf(label)),
        expected,
        reason: label,
      );
    }
  });

  test('a source that marks only dubs leaves the rest as sub', () {
    final videos = [_v('Mp4 1080p'), _v('Mp4 Dub 1080p')];
    expect(streamAudiosIn(videos), StreamAudio.values);
    expect(streamsWithAudio(videos, StreamAudio.sub), [videos.first]);
    expect(streamAudiosIn([_v('1080p')]), isEmpty);
  });

  test('playback follows the version and mirror picked for the title', () {
    expect(chooseStream(aniwave).quality, '1080p - ZokoAnime [Sub]');
    expect(
      chooseStream(
        aniwave,
        choice: _order(['en'], server: 'zokostream'),
        height: 720,
      ).quality,
      '720p - ZokoStream [Dub]',
    );
    // Keeps mirror and size when only the version changes.
    expect(
      chooseStream(
        aniwave,
        preference: '720p - ZokoStream [Sub]',
        choice: _order(['en']),
      ).quality,
      '720p - ZokoStream [Dub]',
    );
    // Something always plays.
    expect(
      chooseStream(
        aniwave.take(4).toList(),
        choice: _order(['en'], server: 'Gone'),
      ).quality,
      '1080p - ZokoAnime [Sub]',
    );
  });

  test('the first language on offer is used', () {
    String play(List<String> codes, [List<Video>? videos]) =>
        chooseStream(videos ?? aniwave, choice: _order(codes)).quality;
    expect(play(['ja', 'en']), '1080p - ZokoAnime [Sub]');
    expect(play(['en', 'ja']), '1080p - ZokoAnime [Dub]');
    expect(play(['hu', 'en']), '1080p - ZokoAnime [Dub]');
    expect(play([]), '1080p - ZokoAnime [Sub]');
    final german = [_v('A Dub'), _v('A German Dub'), _v('A Sub')];
    expect(play(['de', 'en'], german), 'A German Dub');
    expect(play(['en'], german), 'A Dub');
    // A source that names no versions keeps its order.
    expect(play(['en'], [_v('1080p'), _v('720p')]), '1080p');
    expect(parseLanguageOrder(' JP, en,ja,, '), ['ja', 'en']);
  });

  test('a stream picked in the player beats Settings, not the title', () {
    const picked = '720p - ZokoStream [Dub]';
    String play(bool own) => chooseStream(
      aniwave,
      preference: picked,
      choice: _order(['ja', 'en'], own: own),
    ).quality;
    expect(play(false), picked);
    expect(play(true), '720p - ZokoStream [Sub]');
    final after = _order([
      'ja',
      'en',
    ], own: false).preferring(aniwave.last, aniwave);
    expect(after.audio.codes, ['en', 'ja']);
    expect(after.audio.own, isTrue);
  });

  test('a download never changes version when a stream fails', () {
    final auto = downloadStreams(aniwave);
    expect(auto, hasLength(4));
    expect(auto.every((v) => v.quality.contains('[Sub]')), isTrue);
    final dub = downloadStreams(
      aniwave,
      choice: _order(['en', 'ja'], server: 'ZokoStream'),
    );
    expect(dub.first.quality, '1080p - ZokoStream [Dub]');
    expect(dub, hasLength(4));
    expect(
      downloadStreams(
        aniwave.take(4).toList(),
        choice: _order(['en', 'ja']),
      ).map((v) => v.quality),
      aniwave.take(4).map((v) => v.quality),
    );
    expect(downloadStreams([_v('1080p'), _v('720p')]), hasLength(2));
  });

  test('recovery never leaves the version that failed', () {
    final recovery = StreamRecovery();
    var video = aniwave.first;
    for (var i = 0; i < 3; i++) {
      video = recovery.next(aniwave, video)!;
      expect(video.quality, contains('[Sub]'));
    }
    expect(recovery.next(aniwave, video), isNull);
  });

  test('a missing sound device is not a broken stream', () {
    expect(
      recoverableStreamError(
        'Could not open/initialize audio device -> no sound.',
      ),
      isFalse,
    );
    expect(recoverableStreamError('Failed to open https://a/b'), isTrue);
  });

  test('the choice is kept per title', () async {
    final dir = await Directory.systemTemp.createTemp('stream-choice-');
    Hive.init(dir.path);
    addTearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });
    await ReadingProfile.initialize();
    await const StreamChoice(
      audio: LanguageOrder(['en', 'ja'], own: true),
      server: 'A',
    ).save(1);
    expect(StreamChoice.of(1).audio.codes, ['en', 'ja']);
    expect(StreamChoice.of(1).server, 'A');
    // An order from Settings is not written to the title.
    expect(StreamChoice.of(1).subtitles.own, isFalse);
    expect(StreamChoice.of(2).audio.own, isFalse);
    await const StreamChoice().save(1);
    expect(StreamChoice.of(1).audio.own, isFalse);
    await rememberStreamServers(1, aniwave);
    await rememberStreamServers(1, [_v('Extra - Sub')]);
    expect(knownStreamServers(1), ['ZokoAnime', 'ZokoStream', 'Extra']);
  });
}
