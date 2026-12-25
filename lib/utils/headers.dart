import 'dart:async';
import 'dart:convert';

import 'package:mangayomi/eval/http_response_extensions.dart';
import 'package:mangayomi/eval/lib.dart';
import 'package:mangayomi/providers/general_state_provider.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/source_code_errors.dart';
import 'package:mangayomi/utils/utils.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'headers.g.dart';

/// Headers are static per source version, but computing them spins up a full
/// JS/Dart extension runtime. Cache them so widget builds never pay that cost.
final _sourceHeadersCache = <String, Map<String, String>>{};

@riverpod
Map<String, String> headers(
  Ref ref, {
  required String source,
  required String lang,
  required int? sourceId,
  String androidProxyServer = "",
  // Off where the address is not the source's (a tracker's cover), and
  // where the caller merges a page's own headers first.
  bool defaultReferer = true,
}) {
  // Once the last listener drops, wait before actually disposing — this is
  // what covers rapid tab-switch unmount/remount without caching forever.
  // If a new listener shows up before the timer fires, onResume cancels it.
  final link = ref.keepAlive();
  Timer? timer;
  ref.onCancel(() {
    timer = Timer(const Duration(minutes: 5), link.close);
  });
  ref.onResume(() => timer?.cancel());
  ref.onDispose(() => timer?.cancel());
  final mSource = getSource(lang, source, sourceId, installedOnly: true);

  if (mSource == null) return {};

  final cacheKey =
      '${mSource.id}|${mSource.version}|${mSource.sourceCode?.hashCode}|$androidProxyServer';
  final base = _sourceHeadersCache.putIfAbsent(cacheKey, () {
    final headers = <String, String>{};
    // A source whose code will not run (empty, broken, half installed) has
    // no headers of its own, but its covers still load: before, the error
    // reached every cover of it, and the calendar failed to build.
    try {
      final fromSource = mSource.headers;
      if (fromSource != null && fromSource.isNotEmpty) {
        headers.addAll((jsonDecode(fromSource) as Map).toMapStringString!);
      }
      final service = getExtensionService(mSource, androidProxyServer);
      try {
        headers.addAll(service.getHeaders());
      } finally {
        service.dispose();
      }
    } catch (e, stack) {
      SourceCodeErrors.report(mSource, 'Headers', e, stack);
    }
    return headers;
  });

  // A copy: callers add to the map, and [base] is shared.
  final headers = Map<String, String>.of(base);
  if (mSource.sourceCodeLanguage == SourceCodeLanguage.mihon) {
    headers['user-agent'] = ref.watch(userAgentStateProvider);
  }
  return defaultReferer
      ? withDefaultReferer(headers, mSource.baseUrl)
      : headers;
}

bool _hasReferer(Map<String, String> headers) =>
    headers.keys.any((key) => key.toLowerCase() == 'referer');

/// [headers] with the Referer of [fallback] when they have none of their
/// own, whatever its spelling.
Map<String, String> withDefaultRefererFrom(
  Map<String, String> headers,
  Map<String, String> fallback,
) {
  final referer = fallback.entries
      .where((e) => e.key.toLowerCase() == 'referer')
      .firstOrNull;
  if (referer == null || _hasReferer(headers)) return headers;
  return {...headers, referer.key: referer.value};
}

/// [headers] with the source's site as Referer, unless they set one. Image
/// hosts that refuse hotlinking answer 403 without it, and not every
/// extension says so.
Map<String, String> withDefaultReferer(
  Map<String, String> headers,
  String? baseUrl,
) {
  final site = Uri.tryParse(baseUrl?.trim() ?? '');
  if (_hasReferer(headers) ||
      site == null ||
      !(site.isScheme('http') || site.isScheme('https')) ||
      site.host.isEmpty) {
    return headers;
  }
  final url = site.toString();
  return {...headers, 'Referer': url.endsWith('/') ? url : '$url/'};
}
