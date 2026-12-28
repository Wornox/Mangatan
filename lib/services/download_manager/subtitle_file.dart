import 'dart:io';

/// Saves a downloaded episode's subtitle [file], replacing one left by an
/// earlier download: the Dub and the Sub of an episode name theirs alike but
/// differ in text. [fetch] returns null when the source has none to give.
///
/// The file appears only once it is complete, so a failed attempt leaves no
/// empty subtitle behind. Returns whether it was saved.
Future<bool> saveSubtitleFile(
  File file,
  Future<List<int>?> Function() fetch,
) async {
  if (await file.exists() && await file.length() == 0) await file.delete();
  final bytes = await fetch();
  if (bytes == null || bytes.isEmpty) return false;
  await file.parent.create(recursive: true);
  final partial = File('${file.path}.part');
  await partial.writeAsBytes(bytes, flush: true);
  if (await file.exists()) await file.delete();
  await partial.rename(file.path);
  return true;
}
