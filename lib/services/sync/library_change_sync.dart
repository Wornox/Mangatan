// Syncs when the user finishes a chapter or episode, or changes what is in
// the library. Watching the database, rather than each place that changes
// it, covers the readers, the player and every bulk action alike.
import 'dart:async';

import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';

/// Rows a sync itself wrote, and where each one ended up: what came from the
/// other end is nothing to send back.
class AppliedLibraryRows {
  /// Chapter id to whether it is read.
  final read = <int, bool>{};

  /// Manga id to whether it is in the library.
  final inLibrary = <int, bool>{};
}

class LibraryChangeSync {
  LibraryChangeSync({
    required this.enabled,
    required this.busy,
    required this.sync,
    this.delay = const Duration(seconds: 3),
  });

  /// Whether a change is to be synced at all, now.
  final bool Function() enabled;

  /// Whether a sync is running: it may have gathered its rows before the
  /// change, so one more follows it.
  final bool Function() busy;

  final Future<void> Function() sync;

  /// From the first change to the sync, so a burst of them makes one sync.
  final Duration delay;

  Isar? _database;
  final _subscriptions = <StreamSubscription<void>>[];
  Timer? _timer;
  Set<int>? _read;
  Set<int>? _inLibrary;
  bool _due = false;
  bool _checking = false;
  bool _checkAgain = false;

  /// Takes what [database] holds now as already known, and watches from here.
  Future<void> start(Isar database) async {
    if (_database != null) return;
    _database = database;
    _subscriptions
      ..add(database.chapters.watchLazy().listen((_) => _arm()))
      ..add(database.mangas.watchLazy().listen((_) => _arm()));
    final read = await _readIds(database);
    final inLibrary = await _libraryIds(database);
    if (_database == null) return;
    _read = read;
    _inLibrary = inLibrary;
  }

  void stop() {
    _timer?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    _database = null;
    _read = _inLibrary = null;
    _due = false;
  }

  void absorb(AppliedLibraryRows rows) {
    _apply(_read, rows.read);
    _apply(_inLibrary, rows.inLibrary);
  }

  static void _apply(Set<int>? known, Map<int, bool> rows) {
    if (known == null) return;
    for (final MapEntry(:key, :value) in rows.entries) {
      value ? known.add(key) : known.remove(key);
    }
  }

  static Future<Set<int>> _readIds(Isar database) async =>
      (await database.chapters
              .filter()
              .isReadEqualTo(true)
              .idProperty()
              .findAll())
          .whereType<int>()
          .toSet();

  static Future<Set<int>> _libraryIds(Isar database) async =>
      (await database.mangas
              .filter()
              .favoriteEqualTo(true)
              .idProperty()
              .findAll())
          .whereType<int>()
          .toSet();

  // Not restarted by further changes: reading on must not put the sync off.
  void _arm() {
    if (_timer?.isActive ?? false) return;
    _timer = Timer(delay, () => unawaited(_check()));
  }

  Future<void> _check() async {
    if (_checking) {
      _checkAgain = true;
      return;
    }
    _checking = true;
    try {
      final database = _database;
      if (database == null) return;
      final read = await _readIds(database);
      final inLibrary = await _libraryIds(database);
      final knownRead = _read;
      final knownLibrary = _inLibrary;
      // Null until start() has looked, or after stop().
      if (knownRead == null || knownLibrary == null) return;
      if (!_same(knownRead, read) || !_same(knownLibrary, inLibrary)) {
        _due = true;
      }
      _read = read;
      _inLibrary = inLibrary;
      if (!_due) return;
      if (!enabled()) {
        _due = false;
      } else if (busy()) {
        _arm();
      } else {
        _due = false;
        await sync();
      }
    } finally {
      _checking = false;
      if (_checkAgain) {
        _checkAgain = false;
        _arm();
      }
    }
  }

  static bool _same(Set<int> a, Set<int> b) =>
      a.length == b.length && a.containsAll(b);
}
