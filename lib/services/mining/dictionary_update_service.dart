import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:mangayomi/services/hoshidicts/dictionary_storage.dart';
import 'package:mangayomi/services/hoshidicts/hoshidicts_backend.dart';
import 'package:mangayomi/services/hoshidicts/yomitan_kanji_dictionary.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:path/path.dart' as p;

class DictionaryUpdateInfo {
  const DictionaryUpdateInfo({
    required this.dictionary,
    this.latestRevision,
    this.latestDownloadUrl,
    this.hasUpdate = false,
    this.error,
  });

  final InstalledDictionary dictionary;
  final String? latestRevision;
  final String? latestDownloadUrl;
  final bool hasUpdate;
  final String? error;
}

bool hasNewerDictionaryRevision(String? current, String? latest) {
  if (current == null || latest == null) return false;
  final currentValue = current.trim();
  final latestValue = latest.trim();
  if (currentValue == latestValue) return false;
  final numeric = RegExp(r'^(\d+\.)*\d+$');
  if (!numeric.hasMatch(currentValue) || !numeric.hasMatch(latestValue)) {
    return currentValue.compareTo(latestValue) < 0;
  }
  // Date-stamped revisions such as 20240501123000 can exceed an int.
  final currentParts = currentValue.split('.').map(BigInt.parse).toList();
  final latestParts = latestValue.split('.').map(BigInt.parse).toList();
  final length = currentParts.length > latestParts.length
      ? currentParts.length
      : latestParts.length;
  for (var index = 0; index < length; index++) {
    if (index >= currentParts.length) return true;
    if (index >= latestParts.length) return false;
    if (currentParts[index] != latestParts[index]) {
      return currentParts[index] < latestParts[index];
    }
  }
  return false;
}

/// Bytes received so far, and the full size when the server gives one.
typedef DictionaryDownloadProgress = void Function(int received, int? total);

class DictionaryUpdateService {
  DictionaryUpdateService({
    http.Client? client,
    DictionaryStorage? storage,
    HoshidictsLookupBackend? backend,
  }) : _client = client ?? http.Client(),
       _storage = storage ?? DictionaryStorage.instance,
       _backend = backend ?? HoshidictsLookupBackend.instance;

  static final instance = DictionaryUpdateService();

  final http.Client _client;
  final DictionaryStorage _storage;
  final HoshidictsLookupBackend _backend;
  Future<List<DictionaryUpdateInfo>>? _runningAutomaticUpdate;

  Future<List<DictionaryUpdateInfo>> checkAll() async {
    final installed = await _storage.installed();
    final updates = <DictionaryUpdateInfo>[];
    for (final dictionary in installed) {
      updates.add(await check(dictionary));
    }
    await MiningPreferences.setDictionaryLastUpdateCheck(DateTime.now());
    return updates;
  }

  Future<DictionaryUpdateInfo> check(InstalledDictionary dictionary) async {
    if (!dictionary.isUpdatable ||
        dictionary.indexUrl == null ||
        dictionary.indexUrl!.trim().isEmpty) {
      return DictionaryUpdateInfo(dictionary: dictionary);
    }
    try {
      final uri = Uri.parse(dictionary.indexUrl!);
      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'Update index returned HTTP ${response.statusCode}',
          uri: uri,
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Update index is not a JSON object.');
      }
      final latestRevision = decoded['revision']?.toString();
      final latestDownloadUrl =
          decoded['downloadUrl']?.toString() ?? dictionary.downloadUrl;
      return DictionaryUpdateInfo(
        dictionary: dictionary,
        latestRevision: latestRevision,
        latestDownloadUrl: latestDownloadUrl,
        hasUpdate:
            hasNewerDictionaryRevision(dictionary.revision, latestRevision) ||
            (latestDownloadUrl != null &&
                latestDownloadUrl != dictionary.downloadUrl),
      );
    } catch (error) {
      return DictionaryUpdateInfo(
        dictionary: dictionary,
        error: error.toString(),
      );
    }
  }

  /// Downloads the dictionary at [url] and imports it as a new one.
  ///
  /// The files are prepared in [stagingName] beside the installed
  /// dictionaries and moved into place when complete, so an install cut short
  /// leaves no half-imported dictionary, and the next one clears its remains.
  Future<InstalledDictionary> installNew(
    Uri url, {
    required String stagingName,
    bool lowRam = false,
    DictionaryDownloadProgress? onProgress,
    void Function()? onDownloaded,
  }) async {
    final root = await _storage.rootDirectory;
    final stagingRoot = Directory(p.join(root.path, stagingName));
    if (await stagingRoot.exists()) await stagingRoot.delete(recursive: true);
    try {
      final (imported, importedDirectory) = await _downloadAndImport(
        url,
        stagingRoot,
        lowRam: lowRam,
        onProgress: onProgress,
        onDownloaded: onDownloaded,
      );
      final name = imported.title;
      final target = Directory(p.join(root.path, name));
      final installedBefore = [
        for (final dictionary in await _storage.installed(root: root))
          dictionary.name,
      ];
      if (installedBefore.contains(name)) {
        throw StateError('$name is already installed.');
      }
      // Only the remains of an import that never finished can be here.
      if (await target.exists()) await target.delete(recursive: true);
      await importedDirectory.rename(target.path);
      await _storage.recordImport(
        name: name,
        termCount: imported.termCount,
        frequencyCount: imported.freqCount,
        pitchCount: imported.pitchCount,
        kanjiCount: imported.kanjiCount,
        root: root,
      );
      final profile = await MiningPreferences.getActiveDictionaryProfile();
      await MiningPreferences.updateDictionaryProfile(
        profile.withInstalledDictionary(name, installedBefore: installedBefore),
      );
      await _backend.reloadFromStorage();
      return (await _storage.installed(root: root))
          .firstWhere((dictionary) => dictionary.name == name);
    } finally {
      if (await stagingRoot.exists()) {
        await stagingRoot.delete(recursive: true);
      }
    }
  }

  Future<(DictionaryImportResult, Directory)> _downloadAndImport(
    Uri url,
    Directory stagingRoot, {
    bool lowRam = false,
    DictionaryDownloadProgress? onProgress,
    void Function()? onDownloaded,
  }) async {
    final importRoot = Directory(p.join(stagingRoot.path, 'import'));
    final archive = File(p.join(stagingRoot.path, 'dictionary.zip'));
    await importRoot.create(recursive: true);
    await _download(url, archive, onProgress: onProgress);
    onDownloaded?.call();
    final imported = await _backend.importDictionary(
      zipPath: archive.path,
      outputDir: importRoot.path,
      lowRam: lowRam,
    );
    if (!imported.success) throw StateError(imported.errors.join('\n'));
    final directory = Directory(p.join(importRoot.path, imported.title));
    if (!await directory.exists()) {
      throw StateError('The downloaded dictionary did not produce data files.');
    }
    return (imported, directory);
  }

  Future<InstalledDictionary> apply(
    DictionaryUpdateInfo update, {
    bool lowRam = false,
    DictionaryDownloadProgress? onProgress,
    void Function()? onDownloaded,
  }) async {
    final downloadUrl =
        update.latestDownloadUrl ?? update.dictionary.downloadUrl;
    if (downloadUrl == null || downloadUrl.trim().isEmpty) {
      throw StateError(
        '${update.dictionary.displayName} has no update download URL.',
      );
    }
    final root = await _storage.rootDirectory;
    final stagingRoot = Directory(
      p.join(
        root.path,
        '.dictionary-update-${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    final backup = Directory(p.join(stagingRoot.path, 'backup'));
    final target = Directory(p.join(root.path, update.dictionary.name));
    try {
      final (imported, importedDirectory) = await _downloadAndImport(
        Uri.parse(downloadUrl),
        stagingRoot,
        lowRam: lowRam,
        onProgress: onProgress,
        onDownloaded: onDownloaded,
      );
      // Windows cannot move files that are mapped for lookup. Both outcomes
      // below load the dictionaries again.
      await _backend.rebuildQuery(termPaths: const []);
      try {
        if (await target.exists()) await target.rename(backup.path);
        await importedDirectory.rename(target.path);
        await _storage.recordImport(
          name: update.dictionary.name,
          termCount: imported.termCount,
          frequencyCount: imported.freqCount,
          pitchCount: imported.pitchCount,
          kanjiCount: imported.kanjiCount,
          root: root,
        );
        await _backend.reloadFromStorage();
        return (await _storage.installed(root: root)).firstWhere(
          (dictionary) => dictionary.name == update.dictionary.name,
        );
      } catch (_) {
        if (await backup.exists()) {
          if (await target.exists()) await target.delete(recursive: true);
          await backup.rename(target.path);
        }
        await _storage.recordImport(
          name: update.dictionary.name,
          termCount: update.dictionary.hasTerms ? BigInt.one : BigInt.zero,
          frequencyCount: update.dictionary.hasFrequencies
              ? BigInt.one
              : BigInt.zero,
          pitchCount: update.dictionary.hasPitch ? BigInt.one : BigInt.zero,
          kanjiCount: update.dictionary.hasKanji ? BigInt.one : BigInt.zero,
          root: root,
        );
        // The failure may have come after the backend loaded the new files.
        // Point it back at the restored dictionary; the update error is the
        // one worth reporting.
        try {
          await _backend.reloadFromStorage();
        } catch (_) {}
        rethrow;
      }
    } finally {
      if (await stagingRoot.exists()) {
        await stagingRoot.delete(recursive: true);
      }
    }
  }

  Future<List<DictionaryUpdateInfo>> runAutomaticIfDue() async {
    final running = _runningAutomaticUpdate;
    if (running != null) return running;
    final operation = _runAutomaticIfDue();
    _runningAutomaticUpdate = operation;
    try {
      return await operation;
    } finally {
      _runningAutomaticUpdate = null;
    }
  }

  Future<List<DictionaryUpdateInfo>> _runAutomaticIfDue() async {
    if (!await MiningPreferences.getDictionaryAutoUpdateEnabled()) {
      return const [];
    }
    final interval = Duration(
      hours: await MiningPreferences.getDictionaryAutoUpdateIntervalHours(),
    );
    final lastCheck = await MiningPreferences.getDictionaryLastUpdateCheck();
    if (lastCheck != null && DateTime.now().difference(lastCheck) < interval) {
      return const [];
    }
    final results = await checkAll();
    for (final update in results.where((update) => update.hasUpdate)) {
      try {
        await apply(update);
      } catch (_) {
        // A broken remote dictionary must not prevent the remaining
        // dictionaries from updating during the background check.
      }
    }
    return results;
  }

  Future<void> _download(
    Uri uri,
    File destination, {
    DictionaryDownloadProgress? onProgress,
  }) async {
    final request = http.Request('GET', uri);
    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 60));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      await response.stream.drain<void>().catchError((_) {});
      throw HttpException(
        'Dictionary download returned HTTP ${response.statusCode}',
        uri: uri,
      );
    }
    final sink = destination.openWrite();
    try {
      var received = 0;
      // A transfer that stalls would otherwise hang the import for good.
      await sink.addStream(
        response.stream.timeout(const Duration(minutes: 1)).map((chunk) {
          received += chunk.length;
          onProgress?.call(received, response.contentLength);
          return chunk;
        }),
      );
    } finally {
      await sink.close();
    }
  }
}
