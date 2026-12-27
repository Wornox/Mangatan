import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/utils/log/logger.dart';

const _asset = 'assets/recommended_repos.json';

/// The same file on the work branch, so a repository that stops working can be
/// retired, or a new one added, without a new build.
const _liveUrl =
    'https://raw.githubusercontent.com/Wornox/Mangatan/claude/wizardly-darwin-faf2xi/$_asset';

class RecommendedRepo {
  final String name;
  final String url;
  const RecommendedRepo({required this.name, required this.url});
}

/// The repositories [json] lists for [itemType] with the status "working".
/// The others stay in the file as a record and are never offered.
List<RecommendedRepo> parseRecommendedRepos(String json, ItemType itemType) {
  final lists = jsonDecode(json) as Map<String, dynamic>;
  final entries = lists[itemType.name] as List;
  return [
    for (final entry in entries.cast<Map<String, dynamic>>())
      if (entry['status'] == 'working' &&
          Uri.parse(entry['url'] as String).isScheme('https'))
        RecommendedRepo(
          name: entry['name'] as String,
          url: entry['url'] as String,
        ),
  ];
}

/// Reads the list on GitHub, or the copy in the app when that fails.
Future<List<RecommendedRepo>> loadRecommendedRepos(
  ItemType itemType, {
  required Future<String> Function() fetchLive,
  required Future<String> Function() readBundled,
}) async {
  try {
    return parseRecommendedRepos(await fetchLive(), itemType);
  } catch (error) {
    AppLogger.log(
      'Using the bundled recommended repositories: $error',
      logLevel: LogLevel.warning,
    );
    return parseRecommendedRepos(await readBundled(), itemType);
  }
}

final recommendedReposProvider = FutureProvider.autoDispose
    .family<List<RecommendedRepo>, ItemType>(
      (ref, itemType) => loadRecommendedRepos(
        itemType,
        fetchLive: () async {
          final http = MClient.init(reqcopyWith: {'useDartHttpClient': true});
          final response = await http
              .get(Uri.parse(_liveUrl))
              .timeout(const Duration(seconds: 8));
          if (response.statusCode != 200) {
            throw StateError('HTTP ${response.statusCode}');
          }
          return response.body;
        },
        readBundled: () => rootBundle.loadString(_asset),
      ),
    );
