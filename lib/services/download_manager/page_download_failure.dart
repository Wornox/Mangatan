import 'package:path/path.dart' as path;

/// The answer to a page request was not the page.
class PageStatusException implements Exception {
  final int statusCode;

  const PageStatusException(this.statusCode);

  /// The host says the page does not exist, so asking again is pointless.
  bool get isGone => statusCode == 404 || statusCode == 410;

  /// The host turned this request down, as opposed to being busy (408, 429)
  /// or broken (5xx).
  bool get isRefusal =>
      statusCode >= 400 &&
      statusCode < 500 &&
      statusCode != 408 &&
      statusCode != 429;

  @override
  String toString() => 'the site answered with status $statusCode';
}

/// One page that could not be downloaded, and why.
class PageFailure {
  /// The page's number as it is saved, starting at 1; null when its file is
  /// not named after one.
  final int? number;
  final Object error;

  const PageFailure(this.number, this.error);

  PageFailure.forFile(String? fileName, this.error)
    : number = int.tryParse(path.basename(fileName ?? ''));

  @override
  String toString() => 'page ${number ?? '?'}: $error';
}

/// Some of a chapter's pages could not be downloaded. The others are on disk.
class PagesFailedException implements Exception {
  final List<PageFailure> failures;

  /// Pages were left untried because too many failed in a row.
  final bool gaveUp;

  const PagesFailedException(this.failures, {this.gaveUp = false});

  /// Whether everything but the chapter's last page is saved and the site
  /// refuses that one.
  ///
  /// Some sites, MangaHere among them, list one page more than they have. The
  /// reader shows every real page and an error at the very end, but a download
  /// that insists on the extra page can never finish. A page missing further
  /// in is a real gap and never counts.
  bool onlyLastPageRefused(int pageCount) {
    if (gaveUp || pageCount < 2 || failures.length != 1) return false;
    final failure = failures.single;
    final error = failure.error;
    return failure.number == pageCount &&
        error is PageStatusException &&
        error.isRefusal;
  }

  @override
  String toString() {
    final others = failures.length - 1;
    return '${failures.first}'
        '${others > 0 ? ' (and $others more)' : ''}';
  }
}

/// Runs [download], and once more after [refresh] when pages failed.
///
/// Page addresses can expire, and the ones a download starts from may have
/// been remembered since the chapter was last opened: with those, every retry
/// fails the same way. [refresh] asks the source for new ones and says whether
/// it got them.
///
/// Returns whether the chapter is complete but for a last page the site
/// refuses even at a fresh address (see
/// [PagesFailedException.onlyLastPageRefused]).
Future<bool> downloadPagesWithRefresh({
  required Future<void> Function() download,
  required Future<bool> Function() refresh,
  required int Function() pageCount,
}) async {
  try {
    await download();
    return false;
  } on PagesFailedException {
    var refreshed = false;
    try {
      refreshed = await refresh();
    } catch (_) {
      // The page is what failed; that the source is out of reach too adds
      // nothing the reader of the message can use.
    }
    if (!refreshed) rethrow;
  }
  try {
    await download();
    return false;
  } on PagesFailedException catch (failure) {
    if (failure.onlyLastPageRefused(pageCount())) return true;
    rethrow;
  }
}
