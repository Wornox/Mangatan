import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/services/hoshidicts/dictionary_storage.dart';
import 'package:mangayomi/services/hoshidicts/hoshidicts_backend.dart';
import 'package:mangayomi/services/mining/dictionary_update_service.dart';
import 'package:mangayomi/services/mining/jitendex_installer.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:mangayomi/src/rust/api/hoshidicts.dart';
import 'package:mangayomi/src/rust/api/hoshidicts/native.dart';
import 'package:mangayomi/src/rust/frb_generated.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final rust = _FakeRustApi();
  late Directory support;

  setUpAll(() => RustLib.initMock(api: rust));
  tearDownAll(RustLib.dispose);

  setUp(() async {
    support = await Directory.systemTemp.createTemp('jitendex-');
    Hive.init(support.path);
    messenger.setMockMethodCallHandler(pathProvider, (_) async => support.path);
    rust.importError = null;
    HoshidictsLookupBackend.instance.clearSession();
  });

  tearDown(() async {
    await Hive.close();
    messenger.setMockMethodCallHandler(pathProvider, null);
    await support.delete(recursive: true);
  });

  /// Serves release [date]: its index, and its zip in two chunks.
  JitendexInstaller installer(String date, {List<Uri>? requests}) {
    final client = MockClient.streaming((request, _) async {
      requests?.add(request.url);
      if (request.url.host == 'jitendex.org') {
        final body = utf8.encode(jsonEncode(_index(date)));
        return http.StreamedResponse(Stream.value(body), 200);
      }
      final zip = _zip(date);
      final half = zip.length ~/ 2;
      return http.StreamedResponse(
        Stream.fromIterable([zip.sublist(0, half), zip.sublist(half)]),
        200,
        contentLength: zip.length,
      );
    });
    return JitendexInstaller(service: DictionaryUpdateService(client: client));
  }

  Directory dictionaries() => Directory(p.join(support.path, 'dictionaries'));

  List<String> leftovers() => [
    for (final entity in dictionaries().listSync())
      if (p.basename(entity.path).startsWith('.') && entity is Directory)
        p.basename(entity.path),
  ];

  test('downloads, imports and enables Jitendex, with progress', () async {
    // Remains of an install the app was closed during.
    await Directory(p.join(dictionaries().path, '.jitendex-install', 'import'))
        .create(recursive: true);
    final requests = <Uri>[];
    final jitendex = installer('2026-11-23', requests: requests);
    final seen = <(JitendexPhase, double?)>[];
    jitendex.status.addListener(
      () => seen.add((
        jitendex.status.value.phase,
        jitendex.status.value.progress,
      )),
    );

    await jitendex.run();

    expect(requests, [JitendexInstaller.downloadUri]);
    expect(seen.map((item) => item.$1).toSet(), {
      JitendexPhase.checking,
      JitendexPhase.downloading,
      JitendexPhase.importing,
      JitendexPhase.installed,
    });
    expect(seen.map((item) => item.$2).nonNulls.last, 1);
    final installed = await DictionaryStorage.instance.installed();
    expect(installed.single.name, 'Jitendex.org [2026-11-23]');
    expect(installed.single.hasTerms, isTrue);
    expect(rust.termPaths.map(p.basename), ['Jitendex.org [2026-11-23]']);
    final profile = await MiningPreferences.getActiveDictionaryProfile();
    expect(profile.dictionaryOrder, contains('Jitendex.org [2026-11-23]'));
    expect(leftovers(), isEmpty);
  });

  test('installs once, and replaces an older release in place', () async {
    await installer('2026-10-01').run();

    final requests = <Uri>[];
    final same = installer('2026-10-01', requests: requests);
    await same.run();
    expect(same.status.value.phase, JitendexPhase.upToDate);
    expect(requests.map((uri) => uri.host), ['jitendex.org']);

    final newer = installer('2026-11-23');
    await newer.run();
    expect(newer.status.value.phase, JitendexPhase.installed);
    final installed = await DictionaryStorage.instance.installed();
    expect(installed.single.revision, '2026.11.23.0');
    expect(leftovers(), isEmpty);
  });

  test('a second tap while installing does nothing', () async {
    final requests = <Uri>[];
    final jitendex = installer('2026-11-23', requests: requests);
    await Future.wait([jitendex.run(), jitendex.run()]);
    expect(requests, hasLength(1));
  });

  test('a failed import reports why and leaves nothing behind', () async {
    rust.importError = 'disk full';
    final jitendex = installer('2026-11-23');
    await jitendex.run();
    expect(jitendex.status.value.phase, JitendexPhase.failed);
    expect(jitendex.status.value.error, 'disk full');
    expect(await DictionaryStorage.instance.installed(), isEmpty);
    expect(leftovers(), isEmpty);
  });

  test('a failed update keeps the installed release', () async {
    await installer('2026-10-01').run();
    rust.importError = 'disk full';
    final jitendex = installer('2026-11-23');
    await jitendex.run();
    expect(jitendex.status.value.phase, JitendexPhase.failed);
    final installed = await DictionaryStorage.instance.installed();
    expect(installed.single.revision, '2026.10.01.0');
    expect(leftovers(), isEmpty);
  });

  test('a refused download is reported', () async {
    final jitendex = JitendexInstaller(
      service: DictionaryUpdateService(
        client: MockClient((_) async => http.Response('', 503)),
      ),
    );
    await jitendex.run();
    expect(jitendex.status.value.phase, JitendexPhase.failed);
    expect(jitendex.status.value.error, contains('503'));
  });
}

Map<String, Object> _index(String date) => {
  'title': 'Jitendex.org [$date]',
  'format': 3,
  'revision': '${date.replaceAll('-', '.')}.0',
  'isUpdatable': true,
  'indexUrl': 'https://jitendex.org/static/yomitan.json',
  'downloadUrl': '${JitendexInstaller.downloadUri}',
};

List<int> _zip(String date) => ZipEncoder().encode(
  Archive()
    ..addFile(ArchiveFile.string('index.json', jsonEncode(_index(date))))
    ..addFile(ArchiveFile.string('term_bank_1.json', '[]')),
);

class _FakeSession implements HoshiLookupSession {
  @override
  void dispose() {}

  @override
  bool get isDisposed => false;
}

class _FakeRustApi implements RustLibApi {
  String? importError;
  List<String> termPaths = const [];

  @override
  Future<HoshiLookupSession>
  crateApiHoshidictsNativeCreateLookupSession() async => _FakeSession();

  @override
  Future<void> crateApiHoshidictsNativeRebuildQuery({
    required HoshiLookupSession session,
    required List<String> termPaths,
    required List<String> freqPaths,
    required List<String> pitchPaths,
  }) async => this.termPaths = termPaths;

  @override
  Future<HoshiImportResult> crateApiHoshidictsNativeImportDictionary({
    required String zipPath,
    required String outputDir,
    required bool lowRam,
  }) async {
    final error = importError;
    final archive = ZipDecoder().decodeBytes(File(zipPath).readAsBytesSync());
    final index = archive.findFile('index.json')!.content;
    final title = (jsonDecode(utf8.decode(index)) as Map)['title'] as String;
    if (error == null) {
      File(p.join(outputDir, title, 'index.json'))
        ..createSync(recursive: true)
        ..writeAsBytesSync(index);
    }
    return HoshiImportResult(
      success: error == null,
      title: title,
      termCount: BigInt.one,
      metaCount: BigInt.zero,
      freqCount: BigInt.zero,
      pitchCount: BigInt.zero,
      mediaCount: BigInt.zero,
      errors: [?error],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
