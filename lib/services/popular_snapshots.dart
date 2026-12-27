import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/eval/model/m_pages.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/utils/log/logger.dart';
import 'package:path/path.dart' as path;

final popularSnapshotsProvider = Provider<PopularSnapshots>((ref) {
  final snapshots = PopularSnapshots();
  ref.onDispose(snapshots.dispose);
  return snapshots;
});

/// The first Popular page of each source as it was last loaded, one file per
/// source, so global search can show them without asking the sources again.
class PopularSnapshots {
  PopularSnapshots({Future<Directory> Function()? directory})
    : _findDirectory = directory ?? _defaultDirectory;

  final Future<Directory> Function() _findDirectory;
  late final Future<Directory?> _directory = () async {
    try {
      return await _findDirectory();
    } catch (error) {
      AppLogger.log('No folder for the saved Popular lists: $error');
      return null;
    }
  }();

  final _updates = StreamController<int>.broadcast();

  /// The id of each source whose list was just saved.
  Stream<int> get updates => _updates.stream;

  /// Why a source without a saved list has none, until the app restarts.
  /// Without it, a source that is down would be asked at every visit.
  final _misses = <int, PopularMiss>{};

  PopularMiss? missOf(Source source) => _misses[source.id];

  void noteMiss(Source source, PopularMiss miss) {
    if (source.id case final id?) _misses[id] = miss;
  }

  /// The local source reads the device itself, so there is nothing to save.
  static bool covers(Source source) =>
      source.id != null && !(source.name == 'local' && source.lang == '');

  Future<MPages?> load(Source source) async {
    if (!covers(source)) return null;
    final directory = await _directory;
    if (directory == null) return null;
    try {
      final file = _file(directory, source.id!);
      if (!file.existsSync()) return null;
      final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final titles = [
        for (final title in json['titles'] as List)
          _titleFromJson(title as Map<String, dynamic>),
      ];
      return titles.isEmpty
          ? null
          : MPages(list: titles, hasNextPage: json['hasNextPage'] == true);
    } catch (error) {
      // As if it were missing: the source is asked again and it is replaced.
      AppLogger.log('Unreadable Popular list of ${source.name}: $error');
      return null;
    }
  }

  /// Keeps [pages] as the list of [source]. An empty page is not kept: it is
  /// what a blocked or broken site looks like to many extensions, and would
  /// replace a good list.
  Future<void> save(Source source, MPages? pages) async {
    if (!covers(source) || pages == null || pages.list.isEmpty) return;
    final id = source.id!;
    _misses.remove(id);
    final directory = await _directory;
    if (directory == null) return;
    try {
      directory.createSync(recursive: true);
      final file = _file(directory, id);
      // Renamed into place, so closing the app midway leaves the old list.
      File('${file.path}.tmp')
        ..writeAsStringSync(
          jsonEncode({
            'hasNextPage': pages.hasNextPage,
            'titles': [for (final title in pages.list) _titleToJson(title)],
          }),
        )
        ..renameSync(file.path);
    } catch (error) {
      AppLogger.log(
        'Could not save the Popular list of ${source.name}: $error',
      );
      return;
    }
    if (!_updates.isClosed) _updates.add(id);
  }

  void dispose() => _updates.close();

  static File _file(Directory directory, int id) =>
      File(path.join(directory.path, '$id.json'));

  static Future<Directory> _defaultDirectory() async {
    final database = await StorageProvider().getDatabaseDirectory();
    return Directory(path.join(database!.path, 'popular'));
  }
}

/// Why a source has no Popular list to show.
sealed class PopularMiss {
  const PopularMiss();
}

/// It failed with [error], or found nothing when that is empty.
class PopularFailed extends PopularMiss {
  const PopularFailed(this.error);
  final String error;
}

/// Its site blocked the request to [url]; [state] is the search screen's own
/// description of the block.
class PopularBlocked<T> extends PopularMiss {
  const PopularBlocked(this.state, this.url);
  final T state;
  final String url;
}

// Not MManga's own JSON: it writes the status as text and reads a number.
Map<String, dynamic> _titleToJson(MManga title) => {
  'name': title.name,
  'link': title.link,
  'imageUrl': title.imageUrl,
  'description': title.description,
  'author': title.author,
  'artist': title.artist,
  'genre': title.genre,
  'status': title.status?.name,
  'animeFetchType': title.animeFetchType,
  'seasonNumber': title.seasonNumber,
  'backgroundUrl': title.backgroundUrl,
}..removeWhere((_, value) => value == null);

MManga _titleFromJson(Map<String, dynamic> json) => MManga(
  name: json['name'] as String?,
  link: json['link'] as String?,
  imageUrl: json['imageUrl'] as String?,
  description: json['description'] as String?,
  author: json['author'] as String?,
  artist: json['artist'] as String?,
  genre: (json['genre'] as List?)?.cast<String>(),
  status: Status.values.asNameMap()[json['status']] ?? Status.unknown,
  animeFetchType: json['animeFetchType'] as int?,
  seasonNumber: (json['seasonNumber'] as num?)?.toDouble(),
  backgroundUrl: json['backgroundUrl'] as String?,
  chapters: [],
);
