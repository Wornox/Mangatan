import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/more/settings/browse/extension_server/extension_server_utils.dart';
import 'package:mangayomi/services/preview_profile.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Why a folder cannot hold the library.
enum DataFolderProblem {
  /// The app cannot write there.
  notWritable,

  /// It is the folder of the app itself, which an update replaces.
  insideApp,

  /// A test build was pointed at a library that is not its own.
  otherLibrary,
}

class DataFolderException implements Exception {
  const DataFolderException(this.problem);
  final DataFolderProblem problem;

  @override
  String toString() => 'DataFolderException: ${problem.name}';
}

/// The chosen data folder is not there, because its drive is not connected or
/// the folder was moved.
class DataFolderMissing implements Exception {
  const DataFolderMissing(this.path);
  final String path;

  @override
  String toString() => 'DataFolderMissing: $path';
}

/// The folders that have to be known before the database is open, or that
/// belong to this device rather than to a library.
///
/// Kept in a file in the app's support folder, because the database is itself
/// in the data folder. Each isolate reads it once. The app starts again after
/// the data folder has changed, so none keeps using the old one.
class AppFolders {
  AppFolders(this._file, Map<String, dynamic> values)
    : _values = Map.of(values);

  static const fileName = 'folders.json';

  /// The folder in the user's own folder that holds the library unless the
  /// user chooses another one.
  static const defaultDataName = 'MangatanSync-data';
  static const _databases = 'databases';
  static const _databaseName = 'mangayomiDb.isar';

  /// Left in a data folder that a test build started, so that it knows the
  /// folder again and never opens another library.
  static const _previewMarker = 'mangatan-preview.txt';

  final File _file;
  final Map<String, dynamic> _values;

  static Future<AppFolders>? _loaded;

  /// Whether the library can be kept in a folder of the user's choice. Phones
  /// keep the database in storage that belongs to the app.
  static bool get canMoveData => debugCanMoveData ?? Platform.isWindows;

  @visibleForTesting
  static bool? debugCanMoveData;

  @visibleForTesting
  static void debugReset() => _loaded = null;

  @visibleForTesting
  static String? debugHome;

  static Future<AppFolders> load() =>
      _loaded ??= _load().onError((Object error, StackTrace stack) {
        _loaded = null;
        return Future<AppFolders>.error(error, stack);
      });

  static Future<AppFolders> _load() async {
    final support = await getApplicationSupportDirectory();
    return read(File(p.join(support.path, fileName)));
  }

  /// Throws when the file is there and cannot be read. Going on without it
  /// would open an empty library in the place of the user's own.
  static AppFolders read(File file) => AppFolders(
    file,
    file.existsSync()
        ? jsonDecode(file.readAsStringSync()) as Map<String, dynamic>
        : const {},
  );

  /// Goes back to the default data folder when the file cannot be read or
  /// names a folder that is gone.
  static Future<void> forgetData() async {
    AppFolders folders;
    try {
      folders = await load();
    } catch (_) {
      // Damaged: it holds nothing that can be kept.
      final support = await getApplicationSupportDirectory();
      folders = AppFolders(File(p.join(support.path, fileName)), const {});
      _loaded = Future.value(folders);
    }
    folders.setData(null);
  }

  /// The folder of the library when the user has not chosen one, or null when
  /// that is the app's folder in [documents]: a library from before there was
  /// a default folder stays in use.
  static String? defaultData(String documents) {
    // The profile of a test build is its default.
    if (hasPreviewProfile) return null;
    final home = debugHome ?? Platform.environment['USERPROFILE'] ?? '';
    if (home.isEmpty) return null;
    // Some start the app with that folder as the user's folder.
    final folder = p.basename(home) == defaultDataName
        ? home
        : p.join(home, defaultDataName);
    final library = _libraryIn(folder);
    if (library == null) return _libraryIn(documents) == null ? folder : null;
    // The app was started with that folder as the user's folder, and finds the
    // library in Documents as it always did.
    return p.isWithin(documents, library) ? null : library;
  }

  /// The folder of the library in [folder]: itself, the app's folder in it, or
  /// the app's folder in its Documents.
  static String? _libraryIn(String folder) => [
    folder,
    for (final parent in [folder, p.join(folder, 'Documents')])
      for (final name in ['Mangatan', 'Mangayomi']) p.join(parent, name),
  ].where(hasLibrary).firstOrNull;

  /// The folder of the library, or null for the default one.
  String? get data => _values['data'] as String?;

  /// The folder of the Mihon extension server, or null for the default one.
  String? get extensionServer => _values['extensionServer'] as String?;

  void setExtensionServer(String? path) => _set('extensionServer', path);

  /// Used from the next start of the app on.
  ///
  /// [carry] are the folders already chosen in the library that is open now. A
  /// new library in [path] takes them over, see [takeCarried].
  void setData(String? path, {Settings? carry}) {
    _values['carry'] = carry == null
        ? null
        : {
            'downloadLocation': carry.downloadLocation,
            'autoBackupLocation': carry.autoBackupLocation,
            if (extensionServer != null) ...{
              'jrePath': carry.jrePath,
              'extensionServerPath': carry.extensionServerPath,
            },
          };
    if (path != null) {
      final marker = File(p.join(path, _previewMarker));
      if (isPreviewBuild) {
        marker.writeAsStringSync('Library of a Mangatan Sync test build.\n');
      } else if (marker.existsSync()) {
        marker.deleteSync();
      }
    }
    _set('data', path);
  }

  /// Throws [DataFolderMissing] when the chosen data folder is not there.
  void checkData() {
    final path = data;
    if (path != null && !Directory(path).existsSync()) {
      throw DataFolderMissing(path);
    }
  }

  /// Puts the folders chosen before the switch into a library that was just
  /// made. One that was there already keeps its own.
  Future<void> takeCarried(Isar isar) async {
    final carried = _values['carry'];
    if (carried is! Map) return;
    final settings = await isar.settings.get(227);
    if (settings != null &&
        settings.onboardingCompleted == null &&
        await isar.sources.count() == 0) {
      String? take(String key, String? current) =>
          (current ?? '').isEmpty ? carried[key] as String? : current;
      await isar.writeTxn(
        () => isar.settings.put(
          settings
            ..downloadLocation = take(
              'downloadLocation',
              settings.downloadLocation,
            )
            ..autoBackupLocation = take(
              'autoBackupLocation',
              settings.autoBackupLocation,
            )
            ..jrePath = take('jrePath', settings.jrePath)
            ..extensionServerPath = take(
              'extensionServerPath',
              settings.extensionServerPath,
            ),
        ),
      );
    }
    _set('carry', null);
  }

  void _set(String key, Object? value) {
    _values[key] = value;
    _values.removeWhere((_, value) => value == null);
    _file.parent.createSync(recursive: true);
    // Written beside it first: a half written file would hide the library.
    File('${_file.path}.new')
      ..writeAsStringSync(jsonEncode(_values), flush: true)
      ..renameSync(_file.path);
  }

  static bool hasLibrary(String folder) =>
      File(p.join(folder, _databases, _databaseName)).existsSync();

  /// The folder to use when the user picks [picked] for the library: the
  /// library that is in it, or else a folder that holds nothing else.
  ///
  /// Creates it. Throws [DataFolderException] when it cannot be used.
  static String prepareData(String picked) {
    final folder =
        _libraryIn(picked) ??
        (_isEmpty(picked) || p.basename(picked) == defaultDataName
            ? picked
            : p.join(picked, 'Mangatan'));
    final app = p.dirname(Platform.resolvedExecutable);
    if (p.equals(app, folder) || p.isWithin(app, folder)) {
      throw const DataFolderException(DataFolderProblem.insideApp);
    }
    if (isPreviewBuild &&
        hasLibrary(folder) &&
        !File(p.join(folder, _previewMarker)).existsSync()) {
      throw const DataFolderException(DataFolderProblem.otherLibrary);
    }
    _checkWritable(folder);
    return folder;
  }

  /// The folder to use when the user picks [picked] for the extension server:
  /// [picked] when it is empty or has a server in it, or else a new folder.
  static String prepareExtensionServer(String picked) {
    final hasServer =
        Directory(picked).existsSync() &&
        Directory(picked).listSync(followLinks: false).any((entry) {
          final name = p.basename(entry.path);
          return name.startsWith(extensionServerJarPrefix) ||
              name.startsWith(extensionRuntimePrefix);
        });
    final folder = hasServer || _isEmpty(picked)
        ? picked
        : p.join(picked, 'extension_server');
    _checkWritable(folder);
    return folder;
  }

  static bool _isEmpty(String folder) {
    final directory = Directory(folder);
    return !directory.existsSync() || directory.listSync().isEmpty;
  }

  static void _checkWritable(String folder) {
    try {
      Directory(folder).createSync(recursive: true);
      File(p.join(folder, '.mangatan-write-test'))
        ..writeAsStringSync('', flush: true)
        ..deleteSync();
    } on FileSystemException {
      throw const DataFolderException(DataFolderProblem.notWritable);
    }
  }
}
