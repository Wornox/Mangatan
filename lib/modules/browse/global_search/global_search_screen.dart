import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:mangayomi/modules/browse/global_search/blocked_source.dart';
import 'package:mangayomi/services/http/cloudflare_check.dart';
import 'package:mangayomi/utils/log/logger.dart';
import 'package:mangayomi/modules/widgets/in_library_badge.dart';
import 'package:shiori/shiori.dart';
import 'package:mangayomi/modules/browse/sources/widgets/source_list_tile.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/eval/model/m_pages.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/repositories/manga_repository.dart';
import 'package:mangayomi/repositories/source_repository.dart';
import 'package:mangayomi/modules/manga/detail/widgets/migrate_screen.dart';
import 'package:mangayomi/modules/manga/home/manga_home_screen.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/router/router.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/discovery/search_match.dart';
import 'package:mangayomi/services/fetch_gate.dart';
import 'package:mangayomi/services/get_popular.dart';
import 'package:mangayomi/services/popular_snapshots.dart';
import 'package:mangayomi/services/search.dart';
import 'package:mangayomi/utils/cached_network.dart';
import 'package:mangayomi/utils/item_type_localization.dart';
import 'package:mangayomi/utils/constant.dart';
import 'package:mangayomi/utils/headers.dart';
import 'package:mangayomi/utils/language.dart';
import 'package:mangayomi/modules/library/widgets/search_text_form_field.dart';
import 'package:mangayomi/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:mangayomi/modules/widgets/bottom_text_widget.dart';
import 'package:mangayomi/modules/manga/widgets/manga_image_card_widget.dart';
import 'package:super_sliver_list/super_sliver_list.dart';
import 'package:mangayomi/modules/widgets/tv_pill.dart';
import 'package:mangayomi/utils/platform_utils.dart';

class GlobalSearchScreen extends ConsumerStatefulWidget {
  final String? search;
  final ItemType itemType;

  /// Whether this is the Search tab of Browse rather than a page of its own.
  final bool inBrowse;

  /// Whether the Search tab is on show. It asks no source anything before
  /// the first time it is, and catches up with changed sources when it is
  /// again.
  final bool active;

  const GlobalSearchScreen({this.search, required this.itemType, super.key})
    : inBrowse = false,
      active = true;

  const GlobalSearchScreen.inBrowse({
    required this.itemType,
    required this.active,
    super.key,
  }) : inBrowse = true,
       search = null;

  @override
  ConsumerState<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

/// The sources a search asks, by id and version, for the Search tab: it stays
/// open while sources are installed, updated, pinned and hidden beside it.
final _searchableSourcesProvider = StreamProvider.autoDispose
    .family<List<(int, String?)>, ItemType>(
      (ref, itemType) => sourceRepository.watchSearchable(
        itemType,
        pinnedOnly: ref.watch(onlyIncludePinnedSourceStateProvider),
        includeNsfw: ref.watch(showNSFWStateProvider),
      ),
    );

class _GlobalSearchScreenState extends ConsumerState<GlobalSearchScreen>
    with AutomaticKeepAliveClientMixin {
  late String _query;
  final _textEditingController = TextEditingController();
  final _fetchGate = FetchGate();

  final _popularRefresh = _PopularRefresh();
  late final StreamSubscription<int> _popularUpdates;

  /// How many rows pulse while they load: what a window shows at first.
  static const _pulsingRows = 4;

  bool _pinnedOnly = false;

  /// The sources searched: installed, enabled in Browse (a source hidden
  /// there, its language turned off or the source itself, is not searched,
  /// as in Mihon), pinned under the pinned-only setting, and not NSFW unless
  /// shown. Only these rows are read: every source carries its whole APK,
  /// and reading all installed ones to filter them made opening the screen
  /// take a third of a second.
  List<Source> sourceList = const [];

  /// Counts the times [sourceList] was read, so that its rows are built anew.
  int _sourcesRevision = 0;

  /// Whether the sources changed since [sourceList] was read.
  bool _sourcesChanged = true;

  void _readSources() {
    _sourcesChanged = false;
    _sourcesRevision++;
    _pinnedOnly = ref.read(onlyIncludePinnedSourceStateProvider);
    sourceList = sourceRepository.getSearchableByItemType(
      widget.itemType,
      pinnedOnly: _pinnedOnly,
      includeNsfw: ref.read(showNSFWStateProvider),
    );
    _nothingToShow.clear();
    _blocked.value = const {};
  }

  void _onSourcesChanged(List<(int, String?)> sources) {
    final read = [for (final s in sourceList) (s.id!, s.version)];
    _sourcesChanged = _sourcesRevision == 0 || !listEquals(read, sources);
    if (_sourcesChanged && widget.active) setState(_readSources);
  }

  @override
  bool get wantKeepAlive => widget.inBrowse;

  @override
  void didUpdateWidget(GlobalSearchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && _sourcesChanged) _readSources();
  }

  /// Sources that finished with nothing to show, id to the reason and whether
  /// they failed rather than answered without a match.
  ///
  /// They are hidden from the list and gathered into two groups at the bottom,
  /// so the results are not interleaved with a dozen dead extensions, and a
  /// source that failed does not look like one without the title.
  final Map<int, ({String reason, bool failed})> _nothingToShow = {};

  /// Bumped whenever [_nothingToShow] changes. Only the groups at the bottom
  /// listen: a report used to rebuild the whole screen, every source row and
  /// every result card in it, to change them.
  final _nothingToShowRevision = ValueNotifier<int>(0);

  /// Sources whose site blocked the search, by id.
  final _blocked = ValueNotifier<Map<int, BlockedSource>>(const {});

  void _reportBlocked(String query, Source source, BlockedSource? blocked) {
    final id = source.id;
    if (id == null || !mounted || query != _query) return;
    if (blocked == null && !_blocked.value.containsKey(id)) return;
    final next = {..._blocked.value}..remove(id);
    if (blocked != null) next[id] = blocked;
    _blocked.value = next;
  }

  Future<void> _openBlocked(BlockedSource blocked) async {
    final passed = await context.push<Object?>(
      '/mangawebview',
      extra: {
        'url': blocked.url,
        'title': '',
        // Otherwise there is no check to wait for, and the page stays open.
        'closeWhenPassed': blocked.state == BlockState.needsPerson,
      },
    );
    await blocked.retry(passed == true);
  }

  /// The sources whose site blocked the search. Open by default: unlike the
  /// ones below that found nothing, opening one can still bring results.
  Widget _blockedGroup(BuildContext context) {
    final blocked = _blocked.value;
    if (blocked.isEmpty) return const SizedBox.shrink();
    final l10n = l10nLocalizations(context)!;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        dense: true,
        initiallyExpanded: true,
        shape: const Border(),
        collapsedShape: const Border(),
        leading: Icon(
          Symbols.shield_rounded,
          size: 18,
          color: context.shiori.color.fgMuted,
        ),
        title: Text(
          l10n.sources_blocked(blocked.length),
          style: context.shiori.caption,
        ),
        children: [
          for (final source in sourceList)
            if (blocked[source.id] case final entry?)
              ListTile(
                key: ValueKey('blocked ${source.id}'),
                dense: true,
                enabled: entry.state != BlockState.checking,
                onTap: () => _openBlocked(entry),
                title: Text(source.name!),
                subtitle: Text(switch (entry.state) {
                  BlockState.checking => l10n.blocked_checking,
                  BlockState.needsPerson => l10n.blocked_needs_person,
                  BlockState.refused => l10n.blocked_refused,
                  BlockState.unreachable => l10n.blocked_unreachable,
                  BlockState.pageMissing => l10n.blocked_page_missing,
                  BlockState.afterCheck => l10n.blocked_after_check,
                }),
                trailing: entry.state == BlockState.checking
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Symbols.chevron_forward_rounded, size: 18),
              ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _query = widget.search ?? '';
    _textEditingController.text = _query;
    if (widget.active) _readSources();
    // A source listed at the bottom can get its list on its own page.
    _popularUpdates = ref.read(popularSnapshotsProvider).updates.listen((id) {
      if (_query.trim().isEmpty && _nothingToShow.remove(id) != null) {
        _nothingToShowRevision.value++;
      }
    });
  }

  void _refreshPopular() {
    _nothingToShow.clear();
    _nothingToShowRevision.value++;
    _blocked.value = const {};
    unawaited(_popularRefresh.run());
  }

  /// "Populars" and the button that asks every source for its list again.
  Widget _popularHeader(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: ShioriSpace.s16,
        end: ShioriSpace.s8,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.populars,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          ListenableBuilder(
            listenable: _popularRefresh,
            builder: (context, _) => TextButton.icon(
              onPressed: _popularRefresh.isRunning ? null : _refreshPopular,
              icon: _popularRefresh.isRunning
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Symbols.refresh_rounded, size: 18),
              label: Text(l10n.refresh),
            ),
          ),
        ],
      ),
    );
  }

  void _submitQuery(String query) {
    if (query == _query) return;
    // The keyed rows already refresh on a query change. Clearing the field
    // for an intermediate frame also launched a Popular request per source.
    setState(() {
      _query = query;
      _nothingToShow.clear();
      _blocked.value = const {};
    });
  }

  void _reportNothingToShow(
    String query,
    Source source,
    String reason,
    bool failed,
  ) {
    final id = source.id;
    final entry = (reason: reason, failed: failed);
    if (id == null || _nothingToShow[id] == entry) return;
    // Reported from the child's build, so defer the parent rebuild a frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || query != _query) return;
      _nothingToShow[id] = entry;
      _nothingToShowRevision.value++;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (widget.inBrowse) {
      ref.listen(_searchableSourcesProvider(widget.itemType), (_, sources) {
        if (sources.value case final sources?) _onSourcesChanged(sources);
      });
      if (_sourcesRevision == 0) return const SizedBox.shrink();
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(top: ShioriSpace.s4),
            child: Row(
              children: [
                ListenableBuilder(
                  listenable: _textEditingController,
                  builder: (context, _) => SeachFormTextField(
                    autofocus: false,
                    onChanged: (value) {},
                    onPressed: null,
                    onFieldSubmitted: _submitQuery,
                    onSuffixPressed: _clearQuery,
                    controller: _textEditingController,
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _results(context)),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: Container(),
        actions: [
          SeachFormTextField(
            onChanged: (value) {},
            onPressed: () {
              Navigator.pop(context);
            },
            onFieldSubmitted: _submitQuery,
            onSuffixPressed: _clearQuery,
            controller: _textEditingController,
          ),
        ],
      ),
      body: _results(context),
    );
  }

  void _clearQuery() {
    _textEditingController.clear();
    _submitQuery('');
  }

  Widget _results(BuildContext context) {
    final query = _query;
    return sourceList.isEmpty
        // Without this the screen is a search field over a blank page, which
        // reads as "nothing matched" when the truth is that nothing was
        // searched.
        ? _noSources(context)
        // Every row is built rather than lazily. A source that fails or finds
        // nothing collapses to zero height, and a lazy list that estimates
        // extents cannot cope with that: scrolling up builds more rows, they
        // resolve, they collapse, and the content shrinks under the scroll
        // position, so the view fights the finger and never reaches the top.
        // Building all of them keeps the extent stable. There is one row per
        // installed source, and a global search queries all of them anyway.
        //
        // No query yet (fresh open, or cleared) shows each source's Popular
        // list as it was last loaded. Only a source without a saved list is
        // asked for it, until Refresh is pressed.
        : SingleChildScrollView(
            // The field shares the screen with Browse's tabs, so the
            // keyboard goes away as soon as the results are looked at.
            keyboardDismissBehavior: widget.inBrowse
                ? ScrollViewKeyboardDismissBehavior.onDrag
                : null,
            padding: pageBottomInsets(context),
            child: Column(
              children: [
                if (query.trim().isEmpty) _popularHeader(context),
                _ProgressiveRows(
                  key: ValueKey((query, _sourcesRevision)),
                  count: sourceList.length,
                  row: (index) {
                    final source = sourceList[index];
                    return SourceSearchScreen(
                      // Keyed per source as well as per query. They
                      // previously all shared one key, which is not a valid
                      // sibling key.
                      key: ValueKey('$query#${source.id}'),
                      query: query,
                      source: source,
                      fetchGate: _fetchGate,
                      popularRefresh: _popularRefresh,
                      pulses: index < _pulsingRows,
                      onNothingToShow: (reason, {required failed}) =>
                          _reportNothingToShow(query, source, reason, failed),
                      onBlocked: (blocked) =>
                          _reportBlocked(query, source, blocked),
                    );
                  },
                ),
                ValueListenableBuilder(
                  valueListenable: _blocked,
                  builder: (context, _, _) => _blockedGroup(context),
                ),
                ValueListenableBuilder<int>(
                  valueListenable: _nothingToShowRevision,
                  builder: (context, _, _) => Column(
                    children: [
                      _nothingToShowGroup(context, failed: true),
                      _nothingToShowGroup(context, failed: false),
                    ],
                  ),
                ),
              ],
            ),
          );
  }

  /// Why a search over no sources found nothing.
  ///
  /// Three different situations reach here and only one of them is "install
  /// something": the other two are settings that filtered every source out,
  /// and saying "no sources installed" to someone who has ten of them is
  /// worse than saying nothing.
  Widget _noSources(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    // Counted, not read: only needed to say why nothing was searched.
    final installed = sourceRepository.countAddedByItemType(widget.itemType);
    final (String message, String hint) = switch (noSourcesReason(
      installed: installed,
      pinnedOnly: _pinnedOnly,
      candidates: sourceRepository.countAddedByItemType(
        widget.itemType,
        pinnedOnly: _pinnedOnly,
      ),
      enabled: sourceRepository.countAddedByItemType(
        widget.itemType,
        pinnedOnly: _pinnedOnly,
        activeOnly: true,
      ),
    )) {
      NoSourcesReason.noneInstalled => (
        l10n.global_search_no_sources(widget.itemType.localized(l10n)),
        l10n.global_search_no_sources_hint,
      ),
      NoSourcesReason.nonePinned => (
        l10n.global_search_only_pinned(installed),
        l10n.global_search_only_pinned_hint,
      ),
      NoSourcesReason.noneEnabled => (
        l10n.global_search_none_enabled,
        l10n.global_search_none_enabled_hint,
      ),
      NoSourcesReason.allNsfw => (
        l10n.global_search_all_nsfw,
        l10n.global_search_all_nsfw_hint,
      ),
    };

    return ShioriEmptyState(
      kaomoji: '(・_・;)',
      icon: Symbols.extension_off_rounded,
      title: message,
      message: hint,
    );
  }

  /// The error of a source in words that help. Opening the source still shows
  /// the whole error.
  String _shortError(String error) {
    final l10n = l10nLocalizations(context)!;
    if (isConnectionError(error)) return l10n.source_unreachable;
    if (extensionErrorMessage(error) case final message?) {
      return l10n.source_extension_error(message);
    }
    return error.replaceFirst(_bridgePreamble, '');
  }

  static final _bridgePreamble = RegExp(
    r'^.*?rejected the extension request \(HTTP \d+ at [^)]*\)\.\s*',
  );

  /// Collapsed group of every source that [failed], or that found nothing.
  ///
  /// Collapsed by default: it is the part of the screen nobody came for. The
  /// error is kept on each row, since it is the only clue about which
  /// extension is broken.
  Widget _nothingToShowGroup(BuildContext context, {required bool failed}) {
    final entries = [
      for (final entry in _nothingToShow.entries)
        if (entry.value.failed == failed) entry,
    ];
    if (entries.isEmpty) return const SizedBox.shrink();
    final l10n = l10nLocalizations(context)!;
    final byId = {for (final s in sourceList) s.id: s};
    final theme = Theme.of(context);
    return Theme(
      // Drop the divider lines ExpansionTile draws by default.
      data: theme.copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        dense: true,
        shape: const Border(),
        collapsedShape: const Border(),
        leading: Icon(
          failed ? Symbols.error_rounded : Symbols.search_off_rounded,
          size: 18,
          color: context.shiori.color.fgMuted,
        ),
        title: Text(
          failed
              ? l10n.sources_failed(entries.length)
              : l10n.sources_with_no_results(entries.length),
          style: context.shiori.caption,
        ),
        children: [
          for (final entry in entries)
            if (byId[entry.key] != null)
              ListTile(
                dense: true,
                onTap: () {
                  Navigator.of(context, rootNavigator: true).push(
                    createRoute(
                      page: MangaHomeScreen(
                        query: _query,
                        source: byId[entry.key]!,
                        isSearch: _query.trim().isNotEmpty,
                      ),
                    ),
                  );
                },
                title: Text(byId[entry.key]!.name!),
                subtitle: Text(
                  failed ? _shortError(entry.value.reason) : entry.value.reason,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Symbols.chevron_forward_rounded, size: 18),
              ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _popularUpdates.cancel();
    _popularRefresh.dispose();
    _textEditingController.dispose();
    _nothingToShowRevision.dispose();
    _blocked.dispose();
    super.dispose();
  }
}

/// Asks every row for its Popular list again, and knows when all are done.
class _PopularRefresh extends ChangeNotifier {
  final rows = <Future<void> Function()>{};
  bool isRunning = false;
  bool _disposed = false;

  Future<void> run() async {
    if (isRunning) return;
    isRunning = true;
    notifyListeners();
    await Future.wait([for (final row in rows.toList()) row()]);
    isRunning = false;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The source rows of a search, a few more each frame.
///
/// Every row is built rather than lazily (see the screen's build), and
/// building all of them in the frame that opens the screen made that frame
/// take a third of a second on a library with dozens of sources, though
/// only the first few rows are on screen. Each batch is built once and kept,
/// so adding the next does not rebuild the earlier ones.
class _ProgressiveRows extends StatefulWidget {
  const _ProgressiveRows({super.key, required this.count, required this.row});

  final int count;
  final Widget Function(int index) row;

  @override
  State<_ProgressiveRows> createState() => _ProgressiveRowsState();
}

class _ProgressiveRowsState extends State<_ProgressiveRows> {
  static const _batch = 6;
  final _batches = <Widget>[];

  @override
  void initState() {
    super.initState();
    _addBatch();
  }

  void _addBatch() {
    final start = _batches.length * _batch;
    if (start >= widget.count) return;
    final end = (start + _batch).clamp(0, widget.count);
    _batches.add(
      Column(children: [for (var i = start; i < end; i++) widget.row(i)]),
    );
    if (end < widget.count) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(_addBatch);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [..._batches]);
}

class SourceSearchScreen extends ConsumerStatefulWidget {
  final String query;

  final Source source;

  final FetchGate fetchGate;

  /// Runs the Refresh button's request on this row, too.
  final _PopularRefresh _popularRefresh;

  /// Whether the placeholder covers pulse while this row loads.
  final bool pulses;

  /// Called when this source finishes with nothing to show, with the reason
  /// and whether it failed. The parent gathers these into collapsed groups at
  /// the bottom.
  final void Function(String reason, {required bool failed})? onNothingToShow;

  /// Called when this source's site blocks the search, each time that
  /// changes, and with null once the source has answered.
  final void Function(BlockedSource? blocked)? onBlocked;

  const SourceSearchScreen({
    super.key,
    required this.query,
    required this.source,
    required this.fetchGate,
    required this._popularRefresh,
    this.pulses = true,
    this.onNothingToShow,
    this.onBlocked,
  });

  @override
  ConsumerState<SourceSearchScreen> createState() => _SourceSearchScreenState();
}

class _SourceSearchScreenState extends ConsumerState<SourceSearchScreen> {
  late final PopularSnapshots _snapshots = ref.read(popularSnapshotsProvider);
  StreamSubscription<int>? _updates;

  bool get _isPopular => widget.query.trim().isEmpty;
  bool get _hasTitles => pages?.list.isNotEmpty ?? false;

  @override
  void initState() {
    super.initState();
    if (_isPopular) {
      widget._popularRefresh.rows.add(_refreshPopular);
      // The source's own page loads the list again when it is opened.
      _updates = _snapshots.updates.listen((id) async {
        if (id != widget.source.id) return;
        final saved = await _snapshots.load(widget.source);
        if (saved != null) _show(saved);
      });
      _showSavedPopular();
    } else {
      _init();
    }
  }

  @override
  void dispose() {
    widget._popularRefresh.rows.remove(_refreshPopular);
    _updates?.cancel();
    super.dispose();
  }

  /// Shows the saved list, and asks the source only when there is none and it
  /// was not asked in vain since the app started.
  Future<void> _showSavedPopular() async {
    final saved = await _snapshots.load(widget.source);
    if (!mounted) return;
    if (saved != null) return _show(saved);
    switch (_snapshots.missOf(widget.source)) {
      case PopularFailed(:final error):
        _show(null, error: error);
      case PopularBlocked<BlockState>(:final state, :final url):
        _reportBlock(state, url);
      default:
        await _init();
    }
  }

  Future<void> _refreshPopular() async {
    // Still loading for the first time.
    if (!mounted || _isLoading) return _asking;
    setState(() {
      _isLoading = !_hasTitles;
      _blocked = false;
      _errorMessage = '';
      _refreshFailed = false;
    });
    ref.invalidate(getPopularProvider(source: widget.source, page: 1));
    await _init();
  }

  /// Whether the titles shown are older than the last attempt to load them.
  bool _refreshFailed = false;

  Future<void>? _asking;

  String _errorMessage = "";
  bool _isLoading = true;
  MPages? pages;

  /// How many titles the source returned that do not match the search. Its
  /// own page still shows them.
  int _otherTitles = 0;

  /// Set while this source is listed as blocked instead of drawn as a row.
  bool _blocked = false;

  Future<MPages?> _fetch() => widget.fetchGate.run<MPages?>(
    widget.source,
    () => fetchNotingBlocks(
      widget.source,
      // No query: same "Popular" request the source's own tab makes, so an
      // empty global search reads as a discovery feed rather than a blank
      // page, without inventing a heavier request just for this screen.
      () => widget.query.trim().isEmpty
          ? ref.read(getPopularProvider(source: widget.source, page: 1).future)
          : ref.read(
              searchProvider(
                source: widget.source,
                page: 1,
                query: widget.query,
                filterList: const [],
              ).future,
            ),
      beforeRetry: () {
        if (mounted) _forgetAnswer();
      },
    ),
    // A new query replaces every row, and the ones still queued for the
    // old one have nothing left to show.
    isCancelled: () => !mounted,
  );

  Future<void> _init() => _asking = _ask();

  Future<void> _ask() async {
    try {
      final found = await _fetch();
      _show(found);
    } on SourceBlockedException catch (block) {
      // Out of the search's way at once: the check runs beside it.
      unawaited(_passCheck(block));
    } catch (e) {
      _show(null, error: e.toString());
    }
  }

  void _show(MPages? found, {String error = ''}) {
    final missed = error.isNotEmpty || (found?.list.isEmpty ?? true);
    if (_isPopular && missed) {
      _snapshots.noteMiss(widget.source, PopularFailed(error));
    }
    if (!mounted) return;
    // A Popular list that could not be loaded again stays as it was.
    final keepsOld = _isPopular && missed && _hasTitles;
    setState(() {
      _blocked = false;
      _isLoading = false;
      _refreshFailed = keepsOld;
      if (keepsOld) return;
      pages = _isPopular ? found : _onlyGoodMatches(found);
      _errorMessage = error;
    });
    widget.onBlocked?.call(null);
  }

  MPages? _onlyGoodMatches(MPages? found) {
    _otherTitles = 0;
    if (found == null) return null;
    final good = goodMatches(widget.query, found.list, (manga) => manga.name);
    _otherTitles = found.list.length - good.length;
    return MPages(list: good, hasNextPage: found.hasNextPage);
  }

  void _reportBlock(BlockState state, String url) {
    if (_isPopular && state != BlockState.checking) {
      _snapshots.noteMiss(widget.source, PopularBlocked(state, url));
    }
    if (!mounted) return;
    setState(() {
      _blocked = true;
      _isLoading = false;
      _refreshFailed = _hasTitles;
    });
    widget.onBlocked?.call(
      BlockedSource(
        state: state,
        url: url,
        // Without a pass, a block that stays keeps its reason.
        retry: (passed) =>
            _retry(url, ifBlocked: passed ? BlockState.afterCheck : state),
      ),
    );
  }

  /// So that the next [_fetch] asks the source again.
  void _forgetAnswer() {
    if (_isPopular) {
      ref.invalidate(getPopularProvider(source: widget.source, page: 1));
    } else {
      ref.invalidate(
        searchProvider(
          source: widget.source,
          page: 1,
          query: widget.query,
          filterList: const [],
        ),
      );
    }
  }

  Future<void> _passCheck(SourceBlockedException block) async {
    _reportBlock(BlockState.checking, block.url);
    final outcome = await CloudflareChecks.instance.check(block.url);
    if (!mounted) return;
    switch (outcome) {
      case CloudflareOutcome.passed:
        await _retry(block.url);
      case CloudflareOutcome.pageMissing:
        await _retry(block.url, ifBlocked: BlockState.pageMissing);
      case CloudflareOutcome.unreachable || CloudflareOutcome.needsPerson:
        _reportBlock(
          outcome == CloudflareOutcome.needsPerson
              ? BlockState.needsPerson
              : BlockState.unreachable,
          block.url,
        );
        // Several pages at once are slow, and a check often passes the second
        // time. This waits behind the other first checks, and the source can
        // be opened by hand in the meantime.
        final again = await CloudflareChecks.instance.check(block.url);
        if (_blocked && again == CloudflareOutcome.passed) {
          await _retry(block.url);
        }
      case CloudflareOutcome.refused:
        _reportBlock(BlockState.refused, block.url);
    }
  }

  /// Asks again after the source's page has been opened.
  Future<void> _retry(
    String url, {
    BlockState ifBlocked = BlockState.afterCheck,
  }) async {
    if (!mounted) return;
    _reportBlock(BlockState.checking, url);
    _forgetAnswer();
    var result = 'still blocked';
    try {
      final found = await _fetch();
      result = '${found?.list.length ?? 0} titles';
      _show(found);
    } on SourceBlockedException {
      _reportBlock(ifBlocked, url);
    } catch (e) {
      result = 'failed';
      _show(null, error: e.toString());
    }
    AppLogger.log('Search on ${widget.source.name} after its check: $result');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = l10nLocalizations(context)!;

    // A source with nothing to show should not hold a full height slot. Failed
    // and empty sources collapse to a single line, so the sources that did
    // return results stay on screen instead of being pushed off by errors.
    final hasResults = _errorMessage.isEmpty && _hasTitles;
    final collapsed = !_isLoading && !hasResults;

    // Listed by the parent, apart from the sources that found nothing. A saved
    // Popular list stays on screen beside that.
    if (_blocked && !hasResults) return const SizedBox.shrink();

    // A source that errored and a source that returned no match are both a
    // non-event to someone scanning results, so both are handed to the parent
    // and drawn at the bottom rather than each taking a slot in the middle.
    if (collapsed) {
      widget.onNothingToShow?.call(
        _errorMessage.isNotEmpty
            ? _errorMessage.replaceAll(RegExp(r'\s+'), ' ').trim()
            : _otherTitles > 0
            ? l10n.no_good_match(_otherTitles)
            : l10n.no_result,
        failed: _errorMessage.isNotEmpty,
      );
      return const SizedBox.shrink();
    }

    final header = ListTile(
      dense: true,
      onTap: () {
        Navigator.of(context, rootNavigator: true).push(
          createRoute(
            page: MangaHomeScreen(
              query: widget.query,
              source: widget.source,
              // MangaHomeScreen's search tab assumes a non-empty query; an
              // empty one here means this row is showing Popular (our
              // empty-query behavior), so open it on Popular instead of a
              // search tab with nothing to search for.
              isSearch: widget.query.trim().isNotEmpty,
            ),
          ),
        );
      },
      // The source's icon, as in the sources list, so a row of results is
      // found by its look as well as its name.
      leading: SourceIcon(iconUrl: widget.source.iconUrl),
      title: Text(widget.source.name!),
      subtitle: Text(
        _refreshFailed
            ? l10n.popular_not_refreshed
            : languageName(context, widget.source.lang!),
      ),
      trailing: const Icon(Symbols.chevron_forward_rounded),
    );

    // A Scaffold per list row was never needed; it also forces the row to
    // expand, which would defeat the collapse.
    return SizedBox(
      height: 340,
      child: ClipRect(
        child: Column(
          children: [
            header,
            // Only loading or results reach here; failures and empty results
            // returned above as a single header row. No retry: these are almost
            // always a broken extension returning the same error every time, not
            // a transient blip, and the header still opens the source.
            Flexible(
              child: _isLoading
                  // The shape of what is coming: a row of covers. Only the
                  // first rows pulse. All sources load at once, and those
                  // further down are one painted placeholder each: a dozen
                  // animated skeletons per row made opening the screen build
                  // and lay out thousands of widgets, and every one of them
                  // animating made each frame repaint them.
                  ? widget.pulses
                        ? ListView(
                            scrollDirection: Axis.horizontal,
                            physics: const NeverScrollableScrollPhysics(),
                            padding: const EdgeInsets.symmetric(
                              horizontal: ShioriSpace.s8,
                            ),
                            children: [
                              for (var i = 0; i < 6; i++)
                                const Padding(
                                  padding: EdgeInsets.all(ShioriSpace.s4),
                                  child: SizedBox(
                                    width: _cardWidth - ShioriSpace.s8,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      spacing: ShioriSpace.s8,
                                      children: [
                                        ShioriSkeleton.box(
                                          height: _cardHeight - ShioriSpace.s16,
                                          radius: ShioriShape.cover,
                                        ),
                                        ShioriSkeleton.line(),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          )
                        : ExcludeSemantics(
                            child: CustomPaint(
                              size: Size.infinite,
                              painter: _PlaceholderRowPainter(
                                context.shiori.color.fg.withValues(
                                  alpha: Alphas.tint,
                                ),
                              ),
                            ),
                          )
                  : SuperListView.builder(
                      extentPrecalculationPolicy: SuperPrecalculationPolicy(),
                      scrollDirection: Axis.horizontal,
                      padding: isTv
                          ? const EdgeInsets.symmetric(
                              horizontal: ShioriSpace.s8,
                            )
                          : null,
                      itemCount: pages!.list.length,
                      itemBuilder: (context, index) {
                        return MangaGlobalImageCard(
                          manga: pages!.list[index],
                          source: widget.source,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class MangaGlobalImageCard extends ConsumerStatefulWidget {
  final MManga manga;
  final Source source;

  const MangaGlobalImageCard({
    super.key,
    required this.manga,
    required this.source,
  });

  @override
  ConsumerState<MangaGlobalImageCard> createState() =>
      _MangaGlobalImageCardState();
}

const _cardWidth = 150.0;
const _cardHeight = 220.0;

class _MangaGlobalImageCardState extends ConsumerState<MangaGlobalImageCard>
    with AutomaticKeepAliveClientMixin<MangaGlobalImageCard> {
  bool _focused = false;

  /// The library lookup for this card, made once and reused by every build.
  ///
  /// A new stream on each build made the StreamBuilder drop its watch and run
  /// the query again, and every card rebuilds whenever the result list does.
  /// The stream already reports every change, so reusing it shows the same
  /// thing. It is replaced only when the lookup itself changes.
  Stream<List<Manga>>? _favorites;
  ItemType? _favoritesItemType;
  String? _favoritesName;

  Stream<List<Manga>> _favoritesStream() {
    final itemType = widget.source.itemType;
    final name = widget.manga.name;
    if (_favorites == null ||
        itemType != _favoritesItemType ||
        name != _favoritesName) {
      _favoritesItemType = itemType;
      _favoritesName = name;
      _favorites = mangaRepository.watchFavoritesByItemTypeAndName(
        itemType,
        name,
      );
    }
    return _favorites!;
  }

  void _open() {
    pushToMangaReaderDetail(
      ref: ref,
      context: context,
      getManga: widget.manga,
      lang: widget.source.lang!,
      itemType: widget.source.itemType,
      useMaterialRoute: true,
      source: widget.source.name!,
      sourceId: widget.source.id,
    );
  }

  // Matches the long-press-to-favorite convention already used by
  // MangaImageCardListTileWidget: a direct add, no duplicate-across-sources
  // check. That check belongs to the deliberate "Add to library" button on
  // the detail page; a long-press here is a quick action and should stay one.
  void _quickAddToLibrary() {
    pushToMangaReaderDetail(
      ref: ref,
      context: context,
      getManga: widget.manga,
      lang: widget.source.lang!,
      itemType: widget.source.itemType,
      source: widget.source.name!,
      sourceId: widget.source.id,
      addToFavourite: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final getMangaDetail = widget.manga;
    // A bare GestureDetector never takes focus, so on a remote these covers
    // were unreachable: the only focusable things on the screen were the source
    // headers, and the d-pad could never get down into the results. Focus also
    // scrolls the card into view, and ensureVisible walks every enclosing
    // scrollable, so it moves the horizontal strip and the source list both.
    return Focus(
      onFocusChange: (f) {
        setState(() => _focused = f);
        if (f && context.mounted && Scrollable.maybeOf(context) != null) {
          Scrollable.ensureVisible(
            context,
            alignment: 0.5,
            duration: ShioriMotion.standard,
            curve: Curves.easeOut,
          );
        }
      },
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent && tvIsSelectKey(event.logicalKey)) {
          _open();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      // The padding sits outside the scale deliberately: it is the room the
      // focused cover grows into. Inside, it would scale along with the card
      // and buy nothing, which is why the block had to be stretched before.
      child: Padding(
        padding: isTv
            ? const EdgeInsets.symmetric(
                horizontal: ShioriSpace.s8,
                vertical: ShioriSpace.s8,
              )
            : const EdgeInsets.only(left: ShioriSpace.s12),
        child: AnimatedContainer(
          duration: ShioriMotion.fast,
          curve: Curves.easeOut,
          // Matches the library cover: accent ring plus a slight lift.
          transform: Matrix4.identity()
            ..scaleByDouble(
              _focused ? 1.06 : 1.0,
              _focused ? 1.06 : 1.0,
              _focused ? 1.06 : 1.0,
              1,
            ),
          transformAlignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(ShioriShape.cover),
            border: Border.all(
              color: _focused
                  ? context.shiori.color.accentInk
                  : Colors.transparent,
              width: 2,
            ),
          ),
          child: GestureDetector(
            onTap: _open,
            onLongPress: _quickAddToLibrary,
            child: StreamBuilder(
              stream: _favoritesStream(),
              builder: (context, snapshot) {
                final favorites = snapshot.data ?? const <Manga>[];
                final sameSource = favorites.where(
                  (m) =>
                      m.lang == widget.source.lang &&
                      m.source == widget.source.name,
                );
                final matched = sameSource.isNotEmpty
                    ? sameSource.first
                    : (favorites.isNotEmpty ? favorites.first : null);
                final hasData = matched != null;
                return Stack(
                  children: [
                    SizedBox(
                      width: _cardWidth,
                      child: Column(
                        children: [
                          Builder(
                            builder: (context) {
                              if (hasData && matched.customCoverImage != null) {
                                return Image.memory(
                                  matched.customCoverImage as Uint8List,
                                );
                              }
                              return ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  ShioriShape.cover,
                                ),
                                child: cachedNetworkImage(
                                  headers: ref.watch(
                                    headersProvider(
                                      defaultReferer:
                                          !hasData ||
                                          matched.customCoverFromTracker ==
                                              null,
                                      source: widget.source.name!,
                                      lang: widget.source.lang!,
                                      sourceId: widget.source.id,
                                    ),
                                  ),
                                  imageUrl: toImgUrl(
                                    hasData
                                        ? matched.customCoverFromTracker ??
                                              matched.imageUrl ??
                                              ""
                                        : getMangaDetail.imageUrl ?? "",
                                  ),
                                  width: _cardWidth,
                                  height: _cardHeight,
                                  fit: BoxFit.cover,
                                ),
                              );
                            },
                          ),
                          BottomTextWidget(
                            fontSize: context.shiori.text.meta.fontSize,
                            text: widget.manga.name!,
                            isLoading: true,
                            textColor: context.shiori.color.fg,
                            isComfortableGrid: true,
                          ),
                        ],
                      ),
                    ),
                    // Already in the library: a light veil and a label, so the
                    // cover stays recognisable. A near-black veil hid it.
                    Container(
                      width: _cardWidth,
                      height: _cardHeight,
                      color: hasData && matched.favorite!
                          ? inLibraryVeil
                          : null,
                    ),
                    if (hasData && matched.favorite!)
                      PositionedDirectional(
                        top: ShioriSpace.s8,
                        start: ShioriSpace.s8,
                        child: const InLibraryBadge(),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;
}

/// Why a global search has nothing to search.
///
/// Only one of these means "install something". The other two are settings
/// that filtered every source out, and telling someone with ten sources that
/// they have none is worse than saying nothing at all.
enum NoSourcesReason {
  /// Nothing installed for this item type. The novel library on a device that
  /// only ever installed manga extensions, for instance.
  noneInstalled,

  /// Sources exist, but "Only include pinned sources" is on and none of them
  /// are pinned.
  nonePinned,

  /// Every remaining source is hidden in Browse (its language or the source
  /// itself turned off), and hidden sources are not searched.
  noneEnabled,

  /// Sources exist and are not excluded by the pinned setting, so the NSFW
  /// filter is what removed them.
  allNsfw,
}

/// Decides which of the three it is.
///
/// Called only once the searchable list is already known to be empty, so
/// something removed every source and this works out what.
NoSourcesReason noSourcesReason({
  required int installed,
  required bool pinnedOnly,
  int candidates = 0,
  int? enabled,
}) {
  if (installed == 0) return NoSourcesReason.noneInstalled;
  if (pinnedOnly && candidates == 0) return NoSourcesReason.nonePinned;
  if (enabled == 0) return NoSourcesReason.noneEnabled;
  return NoSourcesReason.allNsfw;
}

/// The covers of a row still waiting for its request, painted as the
/// skeleton row looks before its pulse starts.
class _PlaceholderRowPainter extends CustomPainter {
  const _PlaceholderRowPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    const cover = _cardHeight - ShioriSpace.s16;
    const width = _cardWidth - ShioriSpace.s8;
    var left = ShioriSpace.s8 + ShioriSpace.s4;
    while (left < size.width) {
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(left, ShioriSpace.s4, width, cover),
            const Radius.circular(ShioriShape.cover),
          ),
          paint,
        )
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              left,
              ShioriSpace.s4 + cover + ShioriSpace.s8,
              width,
              12,
            ),
            const Radius.circular(ShioriShape.badge),
          ),
          paint,
        );
      left += _cardWidth;
    }
  }

  @override
  bool shouldRepaint(_PlaceholderRowPainter oldDelegate) =>
      oldDelegate.color != color;
}
