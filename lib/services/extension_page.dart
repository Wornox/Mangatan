import 'dart:async';

import 'package:mangayomi/eval/model/m_pages.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/isolate_service.dart';
import 'package:mangayomi/services/m_extension_server.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

Future<void>? _lastTurn;

/// Starts requests one per turn of the event loop.
///
/// A search asks every source at the same moment. Preparing a request can
/// mean encoding a whole APK, and doing that for all of them back to back
/// would freeze the screen. They still all run at the same time.
Future<void> _nextTurn() async {
  final ahead = _lastTurn;
  final turn = Completer<void>();
  _lastTurn = turn.future;
  if (ahead != null) await ahead;
  await Future<void>.delayed(Duration.zero);
  // Forgotten once nobody waits: a finished future still delivers in the zone
  // it was made in, which for a later widget test no longer runs.
  if (identical(_lastTurn, turn.future)) _lastTurn = null;
  turn.complete();
}

/// Bound the entire catalogue request, including server startup, queuing,
/// and plugin code. An HTTP connection timeout alone cannot cover these.
Future<MPages?> fetchExtensionPage(
  Ref ref, {
  required Source source,
  required int page,
  required String serviceType,
  String? query,
  List<dynamic>? filterList,
}) {
  final usesBridge = source.sourceCodeLanguage == SourceCodeLanguage.mihon;
  Future<MPages?> load() async {
    final proxy = usesBridge ? await prepareMihonBridge(ref, source) : '';
    await _nextTurn();
    return getIsolateService.get<MPages?>(
      source: source,
      page: page,
      serviceType: serviceType,
      proxyServer: proxy,
      query: query,
      filterList: filterList,
    );
  }

  // A first APK request may need to start the embedded JVM.
  return load().timeout(
    Duration(seconds: usesBridge ? 60 : 40),
    onTimeout: () => throw TimeoutException(
      '${source.name} took too long to respond. Check your connection and retry.',
    ),
  );
}
