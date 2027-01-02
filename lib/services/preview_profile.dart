import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:mangayomi/services/perf/benchmark_data_root.dart';
import 'package:path/path.dart' as p;
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

/// The file next to the Windows or Linux executable that makes it a test build.
///
/// A file rather than a compile-time flag, so that one build serves as both:
/// the archive of the test build list has it, the one to install does not. The
/// runners look for the same file, to name the window.
const previewMarkerName = 'own-profile.txt';

/// Set by `--dart-define=MANGATAN_PREVIEW=true`, which makes an Android build a
/// test build. android/app/build.gradle reads the same flag to give it an
/// application id of its own, so that it installs next to the real app.
///
/// Android keeps the database and settings of each app apart by that id. Only
/// the folders in shared storage need names of their own, see
/// `StorageProvider`.
const _isAndroidPreview = bool.fromEnvironment('MANGATAN_PREVIEW');

/// The folder of a test build in Android's shared storage, for downloads,
/// backups and local titles.
const androidPreviewFolder = '/storage/emulated/0/MangatanPreview/';

/// Told to the runner when the app starts itself again, so that it does not
/// hand over to the window that is just closing.
const restartedArgument = '--restarted';

/// Shown wherever a test build is asked to sync. Not translated, because only
/// test builds show it.
const previewSyncOffMessage =
    'Sync is off in preview builds, so that a test cannot change the library '
    'on your server and your other devices.';

/// Whether this is a test build. It keeps its data in a profile of its own,
/// never syncs, and leaves the links and file types of the installed app
/// alone.
bool get isPreviewBuild => debugIsPreviewBuild ?? _hasMarker;

@visibleForTesting
bool? debugIsPreviewBuild;

final bool _hasMarker =
    (Platform.isAndroid && _isAndroidPreview) ||
    (Platform.isWindows || Platform.isLinux) &&
        File(p.join(p.dirname(Platform.resolvedExecutable), previewMarkerName))
            .existsSync();

/// Whether this test build keeps its data in a [PreviewProfile]. On Android the
/// system keeps the data of two apps apart, and also keeps this one from
/// reading, and so from copying, the other's library.
bool get hasPreviewProfile => isPreviewBuild && !Platform.isAndroid;

/// In a test build for the desktop, points every path_provider directory of the current
/// isolate at the test profile.
///
/// Like [applyBenchmarkDataRoot], this runs wherever the app first asks for
/// storage, because each isolate has its own path_provider.
void applyPreviewProfile() {
  if (!hasPreviewProfile) return;
  if (PathProviderPlatform.instance is BenchmarkPathProvider) return;
  PathProviderPlatform.instance = BenchmarkPathProvider(
    PreviewProfile.ofThisUser().library.path,
  );
}

/// The folder a test build keeps its data in, shared by all test builds.
///
/// It holds the library in use as `library-N`. Copying a library makes the
/// next one and names it in `next.txt`; the following start switches to it.
/// So a copy never touches files that are open, and one that was interrupted
/// is never used.
class PreviewProfile {
  PreviewProfile(this.root);

  /// Throws rather than fall back to the real library.
  factory PreviewProfile.ofThisUser() {
    final local = Platform.isLinux
        ? linuxDataHome(Platform.environment)
        : Platform.environment['LOCALAPPDATA'] ?? '';
    if (local.isEmpty) {
      throw StateError(
        'A test build needs ${Platform.isLinux ? 'HOME' : 'LOCALAPPDATA'} '
        'for its own library.',
      );
    }
    return PreviewProfile(
      Directory(p.join(local, 'MangatanPreview', 'profile')),
    );
  }

  /// Where apps keep their data on Linux, or an empty text when unknown. The
  /// Mangatan Builds app (tool/preview_app_linux) looks in the same place.
  static String linuxDataHome(Map<String, String> environment) {
    final data = environment['XDG_DATA_HOME'] ?? '';
    // The standard says to ignore a relative one.
    if (p.isAbsolute(data)) return data;
    final home = environment['HOME'] ?? '';
    return home.isEmpty ? '' : p.join(home, '.local', 'share');
  }

  final Directory root;

  File get _current => File(p.join(root.path, 'current.txt'));
  File get _next => File(p.join(root.path, 'next.txt'));
  File get _source => File(p.join(root.path, 'copied-from.txt'));

  static final _libraryName = RegExp(r'^library-(\d+)$');

  /// The library in use.
  Directory get library =>
      Directory(p.join(root.path, _read(_current) ?? 'library-0'));

  /// Switches to the library that was copied last, if there is a new one, and
  /// removes the ones no longer used. Only for the start of the app.
  Future<void> open() async {
    final next = _read(_next);
    if (next != null) {
      if (Directory(p.join(root.path, next)).existsSync()) {
        _current.writeAsStringSync(next, flush: true);
      }
      _next.deleteSync();
    }
    if (!root.existsSync()) return;
    final current = p.basename(library.path);
    for (final (_, directory) in _libraries()) {
      if (p.basename(directory.path) == current) continue;
      try {
        await directory.delete(recursive: true);
      } on FileSystemException {
        // Still open in the app that is closing; the next start gets it.
      }
    }
  }

  /// An empty folder to copy a library into.
  Directory newLibrary() {
    final numbers = [0, for (final (number, _) in _libraries()) number];
    final highest = numbers.reduce((a, b) => a > b ? a : b);
    return Directory(p.join(root.path, 'library-${highest + 1}'))
      ..createSync(recursive: true);
  }

  /// Makes the next start use [copy], which has to be complete.
  void useNext(Directory copy) =>
      _next.writeAsStringSync(p.basename(copy.path), flush: true);

  /// The folder the user last copied from.
  String? get lastSource {
    if (!_source.existsSync()) return null;
    final path = _source.readAsStringSync().trim();
    return path.isEmpty ? null : path;
  }

  set lastSource(String? path) {
    root.createSync(recursive: true);
    _source.writeAsStringSync(path ?? '');
  }

  List<(int, Directory)> _libraries() => [
    if (root.existsSync())
      for (final entry in root.listSync(followLinks: false))
        if (entry is Directory)
          if (_libraryName.firstMatch(p.basename(entry.path)) case final match?)
            (int.parse(match[1]!), entry),
  ];

  String? _read(File file) {
    if (!file.existsSync()) return null;
    final name = file.readAsStringSync().trim();
    return _libraryName.hasMatch(name) ? name : null;
  }
}

/// Whether the app may delete [path], a file of the user's own.
///
/// A copied library still names the local books and videos of the real one,
/// which a test build may open but not delete.
bool mayDeleteUserFile(String path) =>
    !isPreviewBuild ||
    p.isWithin(
      hasPreviewProfile
          ? PreviewProfile.ofThisUser().library.path
          : androidPreviewFolder,
      path,
    );
