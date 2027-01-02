import 'package:http/http.dart' as http;
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/models/track_search.dart';
import 'package:mangayomi/services/anilist_discovery.dart';
import 'package:mangayomi/services/discovery/kitsu_discovery.dart';
import 'package:mangayomi/services/discovery/title_match.dart';
import 'package:mangayomi/services/discovery/trakt_discovery.dart';
import 'package:mangayomi/services/trackers/simkl.dart';
import 'package:mangayomi/utils/error_toast.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The trackers with a page for titles of [itemType], in the order the
/// tracker switch lists them. The local tracker has no site, and Simkl and
/// Trakt know no manga or novels.
List<TrackerProviders> trackersWithPages(ItemType itemType) => [
  TrackerProviders.myAnimeList,
  TrackerProviders.anilist,
  TrackerProviders.kitsu,
  if (itemType == ItemType.anime) ...[
    TrackerProviders.simkl,
    TrackerProviders.trakt,
  ],
];

/// What one tracker calls a title: its id there, and its page when known.
typedef TrackerLink = ({int? syncId, int? mediaId, String? url});

/// A title whose page is wanted on some tracker's site.
class TrackerEntry {
  const TrackerEntry({
    required this.title,
    required this.itemType,
    this.links = const [],
  });

  /// An entry of a tracker's own lists.
  TrackerEntry.fromSearch(TrackSearch track, this.itemType)
    : title = track.title ?? '',
      links = [
        (syncId: track.syncId, mediaId: track.mediaId, url: track.trackingUrl),
      ];

  /// A title of the app, with the trackers it is linked to.
  TrackerEntry.fromManga(Manga manga, Iterable<Track> tracks)
    : title = manga.name ?? '',
      itemType = manga.itemType,
      links = [
        for (final t in tracks)
          (syncId: t.syncId, mediaId: t.mediaId, url: t.trackingUrl),
      ];

  final String title;
  final ItemType itemType;
  final List<TrackerLink> links;

  String get _kind => itemType == ItemType.anime ? 'anime' : 'manga';

  TrackerLink? _link(TrackerProviders tracker) =>
      links.where((l) => l.syncId == tracker.syncId).firstOrNull;

  int? idOn(TrackerProviders tracker) {
    final id = _link(tracker)?.mediaId;
    return id != null && id > 0 ? id : null;
  }

  /// The entry's page on [tracker], when it is linked there.
  String? linkedPage(TrackerProviders tracker) {
    final id = idOn(tracker);
    if (id != null) {
      final page = pageOf(tracker, id);
      if (page != null) return page;
    }
    final url = _link(tracker)?.url?.trim() ?? '';
    // A tracker answer without an id or slug was saved as ".../null".
    if (!url.startsWith('https://') || url.endsWith('/null')) return null;
    // Simkl's pages are under /movies; the saved links say /movie.
    return url.replaceFirst(
      'https://simkl.com/movie/',
      'https://simkl.com/movies/',
    );
  }

  /// The page of [id] on a tracker whose addresses need nothing else.
  String? pageOf(TrackerProviders tracker, int id) => switch (tracker) {
    TrackerProviders.myAnimeList => 'https://myanimelist.net/$_kind/$id',
    TrackerProviders.anilist => 'https://anilist.co/$_kind/$id',
    TrackerProviders.kitsu => 'https://kitsu.app/$_kind/$id',
    _ => null,
  };

  /// The tracker's own search for the title.
  String searchPage(TrackerProviders tracker) {
    final q = Uri.encodeQueryComponent(title);
    return switch (tracker) {
      TrackerProviders.myAnimeList =>
        'https://myanimelist.net/$_kind.php?q=$q&cat=$_kind',
      TrackerProviders.anilist => 'https://anilist.co/search/$_kind?search=$q',
      TrackerProviders.kitsu => 'https://kitsu.app/$_kind?text=$q',
      TrackerProviders.simkl => 'https://simkl.com/search/?type=anime&q=$q',
      _ => 'https://trakt.tv/search?query=$q',
    };
  }
}

/// Finds a title's page on a tracker's site, linked to that tracker or not.
///
/// A linked tracker is answered without the network. Otherwise the ids the
/// other trackers know it by lead to it, or a title that matches exactly.
/// A similar title is not enough: another season's page looks as right as
/// the one asked for, and the site's search lets the person choose.
class TrackerEntryLinker {
  const TrackerEntryLinker([this.catalogs = const TrackerCatalogs()]);

  final TrackerCatalogs catalogs;

  static const _patience = Duration(seconds: 10);

  /// The address to open. [exact] is false when it is only a search page.
  Future<({String url, bool exact})> find(
    TrackerEntry entry,
    TrackerProviders tracker,
  ) async {
    var page = entry.linkedPage(tracker);
    if (page == null) {
      try {
        page = await _lookUp(entry, tracker).timeout(_patience);
      } catch (error, stackTrace) {
        recordError(error, stack: stackTrace, source: 'tracker_entry_link');
      }
    }
    return (url: page ?? entry.searchPage(tracker), exact: page != null);
  }

  Future<String?> _lookUp(TrackerEntry entry, TrackerProviders tracker) async {
    final type = entry.itemType;
    var mal = entry.idOn(TrackerProviders.myAnimeList);
    var anilist = entry.idOn(TrackerProviders.anilist);
    final kitsu = entry.idOn(TrackerProviders.kitsu);

    if (mal == null && anilist == null && kitsu != null) {
      (:mal, :anilist) = await catalogs.idsOfKitsu(type, kitsu);
    }

    final wanted = switch (tracker) {
      TrackerProviders.myAnimeList => mal,
      TrackerProviders.anilist => anilist,
      _ => null,
    };
    if (wanted != null) return entry.pageOf(tracker, wanted);

    final names = [entry.title];
    // Kitsu and Simkl take either id as it is.
    final needsAnilist =
        tracker != TrackerProviders.kitsu &&
            tracker != TrackerProviders.simkl ||
        mal == null && anilist == null;
    if (needsAnilist) {
      final media = mal == null && anilist == null
          ? await _byTitle(type, entry.title)
          : await catalogs.anilistMedia(type, anilistId: anilist, malId: mal);
      if (media != null) {
        anilist = media.id;
        mal ??= media.idMal;
        names.addAll([?media.english, ?media.romaji]);
      }
    }

    switch (tracker) {
      case TrackerProviders.myAnimeList:
        return mal == null ? null : entry.pageOf(tracker, mal);
      case TrackerProviders.anilist:
        return anilist == null ? null : entry.pageOf(tracker, anilist);
      case TrackerProviders.kitsu:
        if (mal == null && anilist == null) return null;
        final id = await catalogs.kitsuId(type, malId: mal, anilistId: anilist);
        return id == null ? null : entry.pageOf(tracker, id);
      case TrackerProviders.simkl:
        if (mal == null && anilist == null) return null;
        return catalogs.simklPage(malId: mal, anilistId: anilist);
      case TrackerProviders.trakt:
        return catalogs.traktPage(names);
      case TrackerProviders.local:
        return null;
    }
  }

  Future<DiscoveryMedia?> _byTitle(ItemType type, String title) async {
    if (title.trim().isEmpty) return null;
    final results = await catalogs.searchAnilist(type, title);
    final match = bestTitleMatch(title, [
      for (final m in results) [?m.english, ?m.romaji, ?m.native],
    ], floor: 1);
    return match == null ? null : results[match];
  }
}

/// The public catalogues [TrackerEntryLinker] asks. None needs an account.
class TrackerCatalogs {
  const TrackerCatalogs();

  Future<List<DiscoveryMedia>> searchAnilist(ItemType type, String title) =>
      fetchDiscoveryPage(
        itemType: type,
        search: title,
        sort: const ['SEARCH_MATCH'],
        perPage: 10,
      );

  Future<DiscoveryMedia?> anilistMedia(
    ItemType type, {
    int? anilistId,
    int? malId,
  }) => fetchAnilistMedia(type, anilistId: anilistId, malId: malId);

  Future<int?> kitsuId(ItemType type, {int? malId, int? anilistId}) =>
      kitsuIdOf(type, malId: malId, anilistId: anilistId);

  Future<({int? mal, int? anilist})> idsOfKitsu(ItemType type, int kitsuId) =>
      externalIdsOfKitsu(type, kitsuId);

  /// Simkl answers with a redirect to the page, which is only read here.
  Future<String?> simklPage({int? malId, int? anilistId}) async {
    final client = http.Client();
    try {
      final request = http.Request(
        'GET',
        Uri.https('api.simkl.com', '/redirect', {
          'to': 'simkl',
          if (malId != null) 'mal': '$malId' else 'anilist': '$anilistId',
          'client_id': simklClientId,
          'app-name': 'mangatan',
          'app-version': (await PackageInfo.fromPlatform()).version,
        }),
      )..followRedirects = false;
      request.headers['User-Agent'] = 'Mangatan';
      final response = await client.send(request);
      await response.stream.drain<void>();
      return simklPageFrom(response.headers['location']);
    } finally {
      client.close();
    }
  }

  Future<String?> traktPage(List<String> names) async {
    final trakt = TraktDiscovery();
    final wanted = names.map(normalizeTitle).toSet();
    for (final type in [TraktMediaType.show, TraktMediaType.movie]) {
      for (final name in names.toSet()) {
        final media = await trakt.resolveByTitle(title: name, type: type);
        final slug = media?.ids.slug;
        if (media == null || slug == null || slug.isEmpty) continue;
        final titles = [media.title, ?media.originalTitle].map(normalizeTitle);
        if (!titles.any(wanted.contains)) continue;
        final path = type == TraktMediaType.movie ? 'movies' : 'shows';
        return 'https://trakt.tv/$path/$slug';
      }
    }
    return null;
  }
}

/// [location] when it is a title's page on Simkl, not its front page or an
/// error page.
String? simklPageFrom(String? location) =>
    RegExp(r'^https://(www\.)?simkl\.com/(anime|tv|movies)/\d+')
        .hasMatch(location ?? '')
    ? location
    : null;
