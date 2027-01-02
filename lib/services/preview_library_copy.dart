import 'dart:convert';
import 'dart:io';

import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/backup_password_fallback.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/download.dart';
import 'package:mangayomi/models/epub_book_progress.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/sync_preference.dart';
import 'package:mangayomi/models/track_preference.dart';
import 'package:mangayomi/services/app_folders.dart';
import 'package:mangayomi/services/preview_profile.dart';
import 'package:path/path.dart' as p;

const _databaseName = 'mangayomiDb.isar';

/// Written into a copied library, and gone once [cleanPreviewLibrary] has
/// removed what must not come along.
const _copiedName = 'copied.json';

/// Why a library was not copied, for the user.
enum LibraryCopyProblem { inUse, changed }

class LibraryCopyException implements Exception {
  const LibraryCopyException(this.problem);
  final LibraryCopyProblem problem;

  @override
  String toString() => 'LibraryCopyException: ${problem.name}';
}

/// A library that another copy of the app uses. Only ever read.
class LibrarySource {
  LibrarySource._(this.folder, this.library, this.support);

  /// The folder the user knows it by.
  final Directory folder;

  /// The app's folder in Documents, with the database and the downloads.
  final Directory library;

  /// The app's folder in AppData, or in ~/.local/share on Linux, with the
  /// dictionaries.
  final Directory? support;

  File get database => File(p.join(library.path, 'databases', _databaseName));

  /// The library in [folder]: a redirected user profile, a Documents folder or
  /// the library folder itself. Null when there is none.
  static LibrarySource? inFolder(Directory folder) {
    final support = Directory(
      p.join(folder.path, 'AppData', 'Roaming', 'kodjodevf', 'Mangatan'),
    );
    // The default folder has the library only, not what is in AppData.
    final besideDefault = p.basename(folder.path) == AppFolders.defaultDataName
        ? Directory(
            p.join(
              folder.parent.path,
              'AppData',
              'Roaming',
              'kodjodevf',
              'Mangatan',
            ),
          )
        : support;
    // The same order in which the app looks for its own folder.
    for (final path in [
      ?_chosenDataFolder(support),
      folder.path,
      for (final parent in [p.join(folder.path, 'Documents'), folder.path])
        for (final name in ['Mangatan', 'Mangayomi']) p.join(parent, name),
    ]) {
      if (!File(p.join(path, 'databases', _databaseName)).existsSync()) {
        continue;
      }
      return LibrarySource._(
        folder,
        Directory(path),
        [
          support,
          besideDefault,
          if (Platform.isLinux)
            Directory(
              p.join(
                PreviewProfile.linuxDataHome(Platform.environment),
                'com.kodjodevf.mangayomi',
              ),
            ),
        ].where((dir) => dir.existsSync()).firstOrNull,
      );
    }
    return null;
  }

  /// The folder the app with this [support] folder keeps its library in, when
  /// the user chose one.
  static String? _chosenDataFolder(Directory support) {
    try {
      return AppFolders.read(File(p.join(support.path, AppFolders.fileName)))
          .data;
    } on Exception {
      return null;
    }
  }

  /// The most recently used library that has a folder of its own in [home],
  /// next to Documents and not in it.
  static LibrarySource? newestIn(Directory home) {
    LibrarySource? newest;
    DateTime? newestUse;
    try {
      for (final entry in home.listSync()) {
        if (entry is! Directory) continue;
        if (p.basename(entry.path) != AppFolders.defaultDataName &&
            !Directory(p.join(entry.path, 'AppData')).existsSync()) {
          continue;
        }
        final source = inFolder(entry);
        if (source == null) continue;
        final use = source.database.lastModifiedSync();
        if (newestUse != null && !use.isAfter(newestUse)) continue;
        newest = source;
        newestUse = use;
      }
    } on FileSystemException {
      // Not readable: the user picks the folder.
    }
    return newest;
  }

  /// Whether an app has the library open: the database holds a lock on its
  /// lock file for as long as it is.
  Future<bool> isInUse() async {
    final lock = File('${database.path}-lck');
    if (!lock.existsSync()) return false;
    RandomAccessFile? file;
    try {
      // Append, because the other write modes would empty the file. Nothing is
      // written to it.
      file = await lock.open(mode: FileMode.append);
      await file.lock(FileLock.exclusive);
      await file.unlock();
      return false;
    } on FileSystemException {
      return true;
    } finally {
      await file?.close();
    }
  }

  /// The size of the downloaded chapters and episodes, in bytes.
  Future<int> downloadsSize() async {
    var size = 0;
    await for (final (file, _) in _files(
      Directory(p.join(library.path, 'downloads')),
    )) {
      size += await file.length();
    }
    return size;
  }
}

/// Copies [source] into a new library of [profile], which the next start uses.
///
/// The settings for syncing and the logins of trackers are still in the copy's
/// database; [cleanPreviewLibrary] removes them before the app reads it.
Future<void> copyLibraryToPreview({
  required LibrarySource source,
  required PreviewProfile profile,
  required bool withDownloads,
  void Function(int copied, int total)? onProgress,
}) async {
  if (await source.isInUse()) {
    throw const LibraryCopyException(LibraryCopyProblem.inUse);
  }
  final before = await source.database.stat();
  final target = profile.newLibrary();
  try {
    // The names the test build's path_provider gives these folders.
    final library = p.join(
      target.path,
      'documents',
      // A folder of any other name is one the user chose.
      p.basename(source.library.path) == 'Mangayomi' ? 'Mangayomi' : 'Mangatan',
    );
    final files = <(File, String)>[
      await for (final (file, path) in _files(
        source.library,
        skip: {
          'AppData',
          'torrents',
          'tmp',
          'backup',
          'pre_import_backup',
          'logs',
        }..addAll([if (!withDownloads) 'downloads']),
      ))
        if (!_isLock(path)) (file, p.join(library, path)),
      // Not `sync` and flutter_secure_storage.dat: they are what this device
      // syncs with and as.
      if (source.support case final support?)
        for (final name in [
          'dictionaries',
          'panel_detection',
          'ocr_models',
          'lnreader-books',
        ])
          await for (final (file, path) in _files(
            Directory(p.join(support.path, name)),
          ))
            (file, p.join(target.path, 'support', name, path)),
    ];

    var total = 0;
    for (final (file, _) in files) {
      total += await file.length();
    }
    var copied = 0;
    for (final (file, path) in files) {
      await Directory(p.dirname(path)).create(recursive: true);
      final copy = await file.copy(path);
      copied += await copy.length();
      onProgress?.call(copied, total);
    }

    final after = await source.database.stat();
    if (await source.isInUse() ||
        after.modified != before.modified ||
        after.size != before.size) {
      throw const LibraryCopyException(LibraryCopyProblem.changed);
    }
    await File(p.join(target.path, _copiedName)).writeAsString(
      jsonEncode({
        'library': [source.library.path, library],
        if (source.support case final support?)
          'support': [support.path, p.join(target.path, 'support')],
        'downloads': withDownloads,
      }),
      flush: true,
    );
    profile.useNext(target);
  } catch (_) {
    try {
      await target.delete(recursive: true);
    } on FileSystemException {
      // The next start removes it.
    }
    rethrow;
  }
}

/// Makes the library of a test build unable to reach what the real one syncs
/// with. Has to finish before anything else reads [isar].
///
/// [root] is the library's folder in the profile, or null without a profile.
Future<void> cleanPreviewLibrary(Isar isar, Directory? root) async {
  await isar.writeTxn(() async {
    // On every start, so that a restored backup cannot bring it back either.
    final synced = await isar.syncPreferences.where().findAll();
    await isar.syncPreferences.clear();
    await isar.syncPreferences.putAll([
      for (final preference in synced)
        SyncPreference(syncId: preference.syncId),
    ]);
  });

  if (root == null) return;
  final note = File(p.join(root.path, _copiedName));
  if (!await note.exists()) return;
  final copied = jsonDecode(await note.readAsString()) as Map<String, dynamic>;
  final moved = [
    for (final key in ['library', 'support'])
      if (copied[key] case [final String from, final String to]) (from, to),
  ];
  String? move(String? path) {
    if (path == null || path.isEmpty) return null;
    for (final (from, to) in moved) {
      if (p.isWithin(from, path)) {
        return p.join(to, p.relative(path, from: from));
      }
    }
    return null;
  }

  await isar.writeTxn(() async {
    // Reading in a test build would move the real progress there as well, and
    // some trackers end the other app's login when this one renews it.
    await isar.trackPreferences.clear();
    await isar.backupPasswordFallbacks.clear();

    var hasDownloads = copied['downloads'] == true;
    final settings = await isar.settings.get(227);
    if (settings != null) {
      // Downloads and backups elsewhere are the real library's.
      if (settings.downloadLocation?.isNotEmpty ?? false) hasDownloads = false;
      await isar.settings.put(
        settings
          ..downloadLocation = ''
          ..autoBackupLocation = ''
          ..jrePath = move(settings.jrePath) ?? settings.jrePath
          ..extensionServerPath =
              move(settings.extensionServerPath) ?? settings.extensionServerPath
          ..localFolders = [
            for (final folder in settings.localFolders ?? const <String>[])
              move(folder) ?? folder,
          ],
      );
    }
    if (!hasDownloads) await isar.downloads.clear();

    final chapters = await isar.chapters
        .filter()
        .archivePathIsNotEmpty()
        .findAll();
    await isar.chapters.putAll([
      for (final chapter in chapters)
        if (move(chapter.archivePath) case final path?)
          chapter..archivePath = path,
    ]);
    final books = await isar.epubBookProgress
        .filter()
        .archivePathIsNotEmpty()
        .findAll();
    await isar.epubBookProgress.putAll([
      for (final book in books)
        if (move(book.archivePath) case final path?) book..archivePath = path,
    ]);
  });
  await note.delete();
}

bool _isLock(String path) => path.endsWith('.lock') || path.endsWith('-lck');

/// The files in [directory] with their paths relative to it, leaving out what
/// [skip] names at the top. Links are read through and never copied as links,
/// because the copy would then still lead to the real library.
Stream<(File, String)> _files(
  Directory directory, {
  Set<String> skip = const {},
}) async* {
  if (!await directory.exists()) return;
  yield* _walk(directory, '', skip, {await directory.resolveSymbolicLinks()});
}

Stream<(File, String)> _walk(
  Directory directory,
  String prefix,
  Set<String> skip,
  Set<String> above,
) async* {
  await for (final entry in directory.list()) {
    final name = p.basename(entry.path);
    if (skip.contains(name)) continue;
    final path = p.join(prefix, name);
    if (entry is File) {
      yield (entry, path);
    } else if (entry is Directory) {
      final real = await entry.resolveSymbolicLinks();
      // A link to a folder it is in would never end.
      if (above.contains(real)) continue;
      yield* _walk(entry, path, const {}, {...above, real});
    }
  }
}
