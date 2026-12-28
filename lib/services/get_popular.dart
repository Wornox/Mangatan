import 'dart:async';

import 'package:mangayomi/eval/model/m_pages.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/local_source_browser.dart';
import 'package:mangayomi/services/extension_page.dart';
import 'package:mangayomi/services/popular_snapshots.dart';
import 'package:mangayomi/services/perf/perf_metrics.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'get_popular.g.dart';

@riverpod
Future<MPages?> getPopular(
  Ref ref, {
  required Source source,
  required int page,
}) => PerfMetrics.trace(PerfFlow.browseSource, label: 'popular', () async {
  if (source.name == "local" && source.lang == "") {
    return buildLocalSourcePage(
      await loadLocalSourceNames(isar, itemType: source.itemType),
      page: page,
    );
  }

  final snapshots = ref.read(popularSnapshotsProvider);
  final pages = await fetchExtensionPage(
    ref,
    page: page,
    source: source,
    serviceType: 'getPopular',
  );
  if (page == 1) unawaited(snapshots.save(source, pages));
  return pages;
});
