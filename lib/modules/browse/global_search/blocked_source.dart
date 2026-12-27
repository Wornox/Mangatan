import 'package:mangayomi/eval/lnreader/http.dart';
import 'package:mangayomi/eval/model/m_pages.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/http/cloudflare_check.dart';

/// Where a source that blocked the search's request stands.
enum BlockState {
  /// Its page is being checked in the background.
  checking,

  /// Its page wants a person.
  needsPerson,

  /// Its site refuses the browser too, without offering a check.
  refused,

  /// Its page did not open in time.
  unreachable,

  /// It still blocks the app, and has no page at the address it was asked for.
  pageMissing,

  /// Its check passed, yet it blocked the request that followed.
  afterCheck,
}

/// A source listed as blocked, and how to have another go at it.
class BlockedSource {
  const BlockedSource({
    required this.state,
    required this.url,
    required this.retry,
  });

  final BlockState state;

  /// The page to open to get past the block.
  final String url;

  /// Asks the source again once its page has been opened, given whether that
  /// page's check passed.
  final Future<void> Function(bool passed) retry;
}

/// Runs [fetch] without waiting for a check when [source]'s site blocks it.
///
/// A block is thrown as a [SourceBlockedException], also when the extension
/// hid it: many read the block page as a page with no titles, which looked
/// like a search that found nothing.
Future<MPages?> fetchNotingBlocks(
  Source source,
  Future<MPages?> Function() fetch,
) async {
  final deferral = ChallengeDeferral([source.baseUrl, source.apiUrl])..open();
  try {
    final pages = await fetch();
    final blocked = deferral.blocked;
    if (blocked != null && (pages?.list.isEmpty ?? true)) throw blocked;
    return pages;
  } on SourceBlockedException {
    rethrow;
  } on LNReaderHttpException catch (error) {
    if (!error.challenge && error.status != 403) rethrow;
    throw SourceBlockedException('${error.url}', statusCode: error.status);
  } catch (_) {
    final blocked = deferral.blocked;
    if (blocked != null) throw blocked;
    rethrow;
  } finally {
    deferral.close();
  }
}
