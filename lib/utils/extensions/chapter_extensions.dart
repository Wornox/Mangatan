import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/repositories/download_repository.dart';
import 'package:mangayomi/repositories/track_repository.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/providers/track_state_providers.dart';
import 'package:mangayomi/router/push_router.dart';
import 'package:mangayomi/utils/extensions/manga_extensions.dart';
import 'package:mangayomi/providers/track_providers.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/download_manager/delete_download.dart';
import 'package:mangayomi/services/download_manager/download_gate.dart';
import 'package:mangayomi/services/download_manager/download_isolate_pool.dart';
import 'package:mangayomi/services/download_manager/downloaded_manga_artifact.dart';
import 'package:mangayomi/services/download_manager/m_downloader.dart';
import 'package:mangayomi/services/mining/mokuro_sidecar_path.dart';
import 'package:mangayomi/utils/chapter_recognition.dart';
import 'package:mangayomi/utils/extensions/string_extensions.dart';
import 'package:mangayomi/utils/log/logger.dart';
import 'package:path/path.dart' as p;
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/eval/model/m_bridge.dart' show botToast;

extension ChapterExtension on Chapter {
  Future<void> pushToReaderView(
    BuildContext context, {
    bool ignoreIsRead = false,
  }) async {
    if (ignoreIsRead || !isRead!) {
      await pushMangaReaderView(context: context, chapter: this);
    } else {
      final filteredChaps = manga.value!.getChapterListForReading();
      bool exist = false;
      for (var filteredChap in filteredChaps) {
        if (filteredChap.toJson().toString() == toJson().toString()) {
          exist = true;
        }
        if (exist && !filteredChap.isRead!) {
          await pushMangaReaderView(context: context, chapter: filteredChap);
          return;
        }
      }
      // Nothing unread after it (the last chapter, all read, or hidden by
      // the filters): open this one again rather than do nothing.
      if (context.mounted) {
        await pushMangaReaderView(context: context, chapter: this);
      }
    }
  }

  /// Stops a download and takes it off the list. What an episode's download
  /// saved so far goes too, or its files would stay without the app knowing
  /// of them. A download still running deletes them itself once it stopped,
  /// see [deleteCancelledEpisode].
  Future<void> cancelDownloads(int? downloadId) async {
    final record = downloadRepository.getById(downloadId ?? id!);
    AppLogger.log('Download cancelled: $_logName');
    await _stopDownload(downloadId);
    // One that never started has saved nothing.
    final started = (record?.succeeded ?? 0) > 0 || (record?.failed ?? 0) > 0;
    if (started && record?.isDownload != true && !isDownloadScheduled(id)) {
      await deleteCancelledEpisode();
    }
  }

  /// Deletes an episode's files after its download was cancelled. Pages of a
  /// cancelled manga chapter stay, a later download continues with them.
  Future<void> deleteCancelledEpisode() async {
    if (manga.value?.itemType != ItemType.anime) return;
    final directory = await StorageProvider().getMangaMainDirectory(this);
    if (directory == null || !isDownloadCancelled(this)) return;
    await _deleteEpisodeFiles(directory);
  }

  /// Clears what an earlier download of this episode left behind, so that a
  /// new one starts fresh. The video is written last, so one without a
  /// finished download on the list is such a leftover.
  Future<void> clearLostEpisode(Directory mangaDirectory) async {
    if (downloadRepository.getById(id!)?.isDownload == true) return;
    final video = File(
      p.join(
        mangaDirectory.path,
        '${name!.replaceForbiddenCharacters(' ')}.mp4',
      ),
    );
    if (!video.existsSync()) return;
    AppLogger.log('Old files found before the download: $_logName');
    await _deleteEpisodeFiles(mangaDirectory);
  }

  Future<void> _deleteEpisodeFiles(Directory mangaDirectory) async {
    final chapterDir = await StorageProvider().getMangaChapterDirectory(
      this,
      mangaMainDirectory: mangaDirectory,
    );
    List<String> delete() {
      final kept = deleteDownloadLeftovers(
        mangaDirectory,
        baseNames: [
          name!.replaceForbiddenCharacters(' '),
          if (chapterDir != null) p.basename(chapterDir.path),
        ],
        chapterId: id,
      );
      try {
        // Made for every download, and empty for most episodes.
        if (chapterDir?.existsSync() ?? false) {
          chapterDir!.deleteSync(recursive: true);
        }
      } catch (_) {
        kept.add(chapterDir!.path);
      }
      return kept;
    }

    final kept = delete();
    if (kept.isEmpty) {
      _logDeleted(kept);
    } else {
      // Not awaited: the next download must not wait for it.
      unawaited(_deleteLater(delete, kept));
    }
  }

  /// Windows does not delete a file that something still holds open, such as
  /// a virus scanner looking at a new one. Tries for some minutes, unless the
  /// episode is downloaded again.
  Future<void> _deleteLater(
    List<String> Function() delete,
    List<String> kept,
  ) async {
    AppLogger.log('Files in use, trying again: $_logName');
    for (var i = 0; kept.isNotEmpty && i < 40; i++) {
      await Future<void>.delayed(Duration(seconds: i < 10 ? 1 : 10));
      if (isDownloadScheduled(id) || !isDownloadCancelled(this)) return;
      kept = delete();
    }
    _logDeleted(kept);
  }

  String get _logName => '${manga.value?.name}, $name';

  void _logDeleted(List<String> kept) {
    AppLogger.log(
      kept.isEmpty
          ? 'Files deleted: $_logName'
          : 'Files deleted: $_logName, except ${kept.map(p.basename).join(', ')}',
    );
    if (kept.isEmpty) return;
    botToast(
      '$name: some files are in use and could not be deleted. '
      'Close the episode, then download and delete it again.',
    );
  }

  Future<void> _stopDownload(int? downloadId) {
    // Cancel via the Isolate pool (new system)
    DownloadIsolatePool.instance.cancelTask('$id');
    DownloadIsolatePool.instance.cancelTask('m3u8_$id');

    // Clean the map for compatibility
    isolateChapsSendPorts.remove('$id');

    return downloadRepository.deleteAll([id!, ?downloadId]);
  }

  Future<void> deleteDownloadedFiles() async {
    final download = downloadRepository.getById(id!);
    if (download == null) return;
    // First, so a download still running does not write the files again.
    await _stopDownload(download.id);
    for (var i = 0; isDownloadScheduled(id) && i < 50; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }

    final storageProvider = StorageProvider();
    final chapterName = name!.replaceForbiddenCharacters(' ');

    final mangaDirList = <Directory>[];
    final defaultMangaDir = await storageProvider.getMangaMainDirectory(this);
    if (defaultMangaDir != null) mangaDirList.add(defaultMangaDir);

    final folders =
        isar.settings.getSync(227)?.localFolders ?? const <String>[];
    for (final folderPath in folders) {
      if (folderPath.isEmpty) continue;
      mangaDirList.add(
        Directory(
          p.join(
            folderPath,
            manga.value!.name!.replaceForbiddenCharacters('_'),
          ),
        ),
      );
    }

    final kept = <String>[];
    for (final mangaDir in mangaDirList) {
      final chapterDir = await storageProvider.getMangaChapterDirectory(
        this,
        mangaMainDirectory: mangaDir,
      );

      try {
        final cbzFile = downloadedMangaChapterCbz(mangaDir, this);
        if (cbzFile.existsSync()) cbzFile.deleteSync();
        final sidecar = mokuroSidecarFor(cbzFile);
        if (sidecar.existsSync()) sidecar.deleteSync();
      } catch (_) {}
      try {
        chapterDir?.deleteSync(recursive: true);
      } catch (_) {}
      kept.addAll(
        deleteDownloadLeftovers(
          mangaDir,
          baseNames: [
            chapterName,
            if (chapterDir != null) p.basename(chapterDir.path),
          ],
          chapterId: id,
        ),
      );
    }
    _logDeleted(kept);
  }

  void updateTrackChapterRead(dynamic ref) {
    if (!(ref is WidgetRef || ref is Ref)) return;
    final updateProgressAfterReading = ref.read(
      updateProgressAfterReadingStateProvider,
    );
    if (!updateProgressAfterReading) return;
    final manga = this.manga.value!;
    final chapterNumber = ChapterRecognition()
        .resolveEpisodeNumber(
          manga.name!,
          name!,
          sourceEpisodeNumber: this.chapterNumber,
        )
        .toInt();

    final tracks = isar.tracks
        .filter()
        .idIsNotNull()
        .itemTypeEqualTo(manga.itemType)
        .mangaIdEqualTo(manga.id!)
        .findAllSync();

    for (var track in tracks) {
      final service = trackRepository.findPreferenceBySyncId(track.syncId);
      if (!(service == null || chapterNumber <= (track.lastChapterRead ?? 0))) {
        if (track.status != TrackStatus.completed) {
          final isFirstRead = (track.lastChapterRead ?? 0) == 0;
          track.lastChapterRead = chapterNumber;
          if (track.lastChapterRead == track.totalChapter &&
              (track.totalChapter ?? 0) > 0) {
            track.status = TrackStatus.completed;
            track.finishedReadingDate = DateTime.now().millisecondsSinceEpoch;
          } else {
            track.status = manga.itemType == ItemType.manga
                ? TrackStatus.reading
                : TrackStatus.watching;
            if (isFirstRead) {
              track.startedReadingDate = DateTime.now().millisecondsSinceEpoch;
            }
          }
        }
        // Not on this ref: the reader or player it may belong to can close
        // before the tracker answers.
        ref.read(trackerSyncProvider.notifier).update(track, manga.itemType);
      }
    }
  }
}
