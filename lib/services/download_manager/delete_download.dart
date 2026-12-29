import 'dart:io';

import 'package:path/path.dart' as p;

/// The start of the names of an episode's folders for unfinished parts.
String hlsPartsPrefix(int? chapterId) => '.tmp_hls_${chapterId ?? 0}_';

/// Deletes what a download left in a title's [directory]: the video or text,
/// an unfinished one, the subtitles, separate sound and the parts of an interrupted
/// download. [baseNames] are the names the chapter's files can have; only
/// exact matches go, so other chapters are untouched.
///
/// A file that cannot be deleted, because it is playing for example, does
/// not keep the others. Returns the paths that stayed.
List<String> deleteDownloadLeftovers(
  Directory directory, {
  required Iterable<String> baseNames,
  required int? chapterId,
}) {
  final kept = <String>[];
  void delete(FileSystemEntity entity) {
    try {
      if (entity.existsSync()) entity.deleteSync(recursive: true);
    } catch (_) {
      kept.add(entity.path);
    }
  }

  for (final name in baseNames.toSet()) {
    if (name.trim().isEmpty) continue;
    for (final extension in const ['.mp4', '.html']) {
      delete(File(p.join(directory.path, '$name$extension')));
      delete(File(p.join(directory.path, '$name$extension.part')));
    }
    delete(Directory(p.join(directory.path, '${name}_subtitles')));
    delete(Directory(p.join(directory.path, '${name}_audio')));
  }
  try {
    final prefix = hlsPartsPrefix(chapterId);
    for (final entry in directory.listSync()) {
      if (entry is Directory && p.basename(entry.path).startsWith(prefix)) {
        delete(entry);
      }
    }
  } catch (_) {}
  return kept;
}
