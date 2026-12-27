import 'dart:async';

import 'package:mangayomi/eval/model/m_pages.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/isolate_service.dart';
import 'package:mangayomi/services/m_extension_server.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

Future<void> _turns = Future.value();

/// Starts requests one per turn of the event loop.
///
/// A search asks every source at the same moment. Preparing a request can
/// mean encoding a whole APK, and doing that for all of them back to back
/// would freeze the screen. They still all run at the same time.
Future<void> _nextTurn() =>
    _turns = _turns.then((_) => Future<void>.delayed(Duration.zero));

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
