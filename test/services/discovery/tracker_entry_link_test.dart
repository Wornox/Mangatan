import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/models/track_search.dart';
import 'package:mangayomi/services/anilist_discovery.dart';
import 'package:mangayomi/services/discovery/kitsu_discovery.dart';
import 'package:mangayomi/services/discovery/tracker_entry_link.dart';

class _Catalogs extends TrackerCatalogs {
  _Catalogs({this.media = const [], this.down = false});

  final List<DiscoveryMedia> media;
  final bool down;
  final asked = <String>[];

  void _ask(String what) {
    asked.add(what);
    if (down) throw Exception('offline');
  }

  @override
  Future<List<DiscoveryMedia>> searchAnilist(
    ItemType type,
    String title,
  ) async {
    _ask('search');
    return media;
  }

  @override
  Future<DiscoveryMedia?> anilistMedia(
    ItemType type, {
    int? anilistId,
    int? malId,
  }) async {
    _ask('media');
    return media
        .where((m) => m.id == anilistId || malId != null && m.idMal == malId)
        .firstOrNull;
  }

  @override
  Future<int?> kitsuId(ItemType type, {int? malId, int? anilistId}) async {
    _ask('kitsu mal=$malId anilist=$anilistId');
    return 777;
  }

  @override
  Future<({int? mal, int? anilist})> idsOfKitsu(
    ItemType type,
    int kitsuId,
  ) async {
    _ask('ids of kitsu');
    return (mal: 13, anilist: 30013);
  }

  @override
  Future<String?> simklPage({int? malId, int? anilistId}) async {
    _ask('simkl mal=$malId anilist=$anilistId');
    return 'https://simkl.com/anime/1/x';
  }

  @override
  Future<String?> traktPage(List<String> names) async {
    _ask('trakt $names');
    return null;
  }
}

void main() {
  final onePiece = DiscoveryMedia(
    id: 30013,
    idMal: 13,
    romaji: 'ONE PIECE',
    english: 'One Piece',
  );

  TrackerEntry entry(
    List<TrackerLink> links, {
    ItemType type = ItemType.manga,
    String title = 'One Piece',
  }) => TrackerEntry(title: title, itemType: type, links: links);

  Future<String> url(
    _Catalogs catalogs,
    TrackerEntry e,
    TrackerProviders tracker, {
    bool exact = true,
  }) async {
    final found = await TrackerEntryLinker(catalogs).find(e, tracker);
    expect(found.exact, exact);
    return found.url;
  }

  test('an AniList entry without a saved link opens by its id, offline', () {
    final catalogs = _Catalogs(down: true);
    final e = TrackerEntry.fromSearch(
      TrackSearch(syncId: 2, mediaId: 30013, title: 'x', trackingUrl: ''),
      ItemType.novel,
    );
    expect(
      url(catalogs, e, TrackerProviders.anilist),
      completion('https://anilist.co/manga/30013'),
    );
    expect(catalogs.asked, isEmpty);
  });

  test('one tracker leads to the others by id', () async {
    final catalogs = _Catalogs(media: [onePiece]);
    final anilist = entry([(syncId: 2, mediaId: 30013, url: '')]);
    final mal = entry([(syncId: 1, mediaId: 13, url: null)]);
    final kitsu = entry([(syncId: 3, mediaId: 38, url: null)]);
    expect(
      await url(catalogs, anilist, TrackerProviders.myAnimeList),
      'https://myanimelist.net/manga/13',
    );
    expect(
      await url(catalogs, mal, TrackerProviders.anilist),
      'https://anilist.co/manga/30013',
    );
    expect(
      await url(catalogs, mal, TrackerProviders.kitsu),
      'https://kitsu.app/manga/777',
    );
    expect(
      await url(catalogs, kitsu, TrackerProviders.myAnimeList),
      'https://myanimelist.net/manga/13',
    );
    expect(catalogs.asked, isNot(contains('search')));
  });

  test('a title without trackers needs an exact match', () async {
    final catalogs = _Catalogs(media: [onePiece]);
    expect(
      await url(catalogs, entry(const []), TrackerProviders.myAnimeList),
      'https://myanimelist.net/manga/13',
    );
    expect(
      await url(
        catalogs,
        entry(const [], title: 'One Piece & Friends 2'),
        TrackerProviders.myAnimeList,
        exact: false,
      ),
      'https://myanimelist.net/manga.php?q=One+Piece+%26+Friends+2&cat=manga',
    );
  });

  test('falls back to the search page when nothing answers', () async {
    for (final tracker in trackersWithPages(ItemType.anime)) {
      final found = await url(
        _Catalogs(down: true),
        entry(const [], type: ItemType.anime),
        tracker,
        exact: false,
      );
      expect(found, contains('One+Piece'));
    }
  });

  test('anime: Simkl by id, Trakt by every known name', () async {
    final catalogs = _Catalogs(media: [onePiece]);
    final e = entry(
      [(syncId: 1, mediaId: 13, url: null)],
      type: ItemType.anime,
      title: 'Wan Pisu',
    );
    await url(catalogs, e, TrackerProviders.simkl);
    await url(catalogs, e, TrackerProviders.trakt, exact: false);
    expect(catalogs.asked, [
      'simkl mal=13 anilist=null',
      'media',
      'trakt [Wan Pisu, One Piece, ONE PIECE]',
    ]);
  });

  test('saved Simkl and Trakt links', () {
    String? page(int syncId, String url) => entry(
      [(syncId: syncId, mediaId: 5, url: url)],
    ).linkedPage(TrackerProviders.values.firstWhere((t) => t.syncId == syncId));
    expect(page(4, 'https://simkl.com/movie/5'), 'https://simkl.com/movies/5');
    expect(
      page(5, 'https://trakt.tv/shows/one-piece'),
      'https://trakt.tv/shows/one-piece',
    );
    expect(page(5, 'https://trakt.tv/shows/null'), isNull);
  });

  test('manga and novels have no Simkl or Trakt page, none a local one', () {
    expect(trackersWithPages(ItemType.novel), hasLength(3));
    expect(
      trackersWithPages(ItemType.anime),
      isNot(contains(TrackerProviders.local)),
    );
  });

  test('reads Kitsu mappings and Simkl redirects', () {
    expect(
      kitsuIdFromMappings({
        'included': [
          {'type': 'anime', 'id': '1'},
          {'type': 'manga', 'id': '38'},
        ],
      }, 'manga'),
      38,
    );
    expect(
      externalIdsFromMappings({
        'data': [
          {
            'attributes': {
              'externalSite': 'myanimelist/manga',
              'externalId': '13',
            },
          },
        ],
      }, 'manga'),
      (mal: 13, anilist: null),
    );
    expect(simklPageFrom('https://simkl.com/anime/37226/sao'), isNotNull);
    expect(simklPageFrom('https://simkl.com/'), isNull);
    expect(simklPageFrom(null), isNull);
  });
}
