import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:mangayomi/services/http/cf_proxy_store.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/utils/error_toast.dart';
import 'package:mangayomi/utils/log/log.dart';

/// How opening a blocked page in a web view ended.
enum CloudflareOutcome {
  /// The page opened, and its cookies are saved for the source's requests.
  passed,

  /// A challenge was still on the page when the time ran out.
  needsPerson,

  /// The site refused the page without a challenge, or did not open at all.
  refused,
}

/// A site answered a source's request with a block instead of content.
class SourceBlockedException implements Exception {
  const SourceBlockedException(this.url, {this.statusCode = 403, this.outcome});

  final String url;
  final int statusCode;

  /// How the automatic check ended. Null when none ran.
  final CloudflareOutcome? outcome;

  @override
  String toString() {
    final host = Uri.tryParse(url)?.host ?? url;
    return outcome == CloudflareOutcome.passed
        ? '$host still blocks the app after its check passed (HTTP $statusCode).'
        : '$host blocked the request (HTTP $statusCode).';
  }
}

/// While open, a block on one of [hosts] is noted here and answered at once,
/// with no automatic check and no message. A search over many sources uses
/// it: the blocked ones are listed, and checked apart from the search.
class ChallengeDeferral {
  ChallengeDeferral(Iterable<String?> urls)
    : hosts = {
        for (final url in urls)
          if (Uri.tryParse(url ?? '')?.host case final host?
              when host.isNotEmpty)
            host,
      };

  static final _open = <ChallengeDeferral>{};

  final Set<String> hosts;
  SourceBlockedException? blocked;

  void open() => _open.add(this);
  void close() => _open.remove(this);

  /// Notes a block on [url]. False when nobody defers that host, so the
  /// caller handles the block itself.
  static bool note(String url, int statusCode) {
    final deferrals = _covering(url);
    for (final deferral in deferrals) {
      deferral.blocked ??= SourceBlockedException(url, statusCode: statusCode);
    }
    return deferrals.isNotEmpty;
  }

  static List<ChallengeDeferral> _covering(String url) {
    // A configured bypass proxy answers by itself, without a web view.
    if (_open.isEmpty || CfProxyStore.url.trim().isNotEmpty) return const [];
    final host = Uri.tryParse(url)?.host ?? '';
    return [
      for (final deferral in _open)
        if (deferral.hosts.any((h) => MClient.hostsMatch(h, host))) deferral,
    ];
  }
}

/// Decides from what a web view has shown so far whether a check is over.
/// Null while it is not.
///
/// [before] and [now] are the `cf_clearance` cookie. One left from an earlier
/// check is no sign of a pass: it is still there when it has stopped working.
@visibleForTesting
CloudflareOutcome? judgeCloudflareCheck({
  required String? before,
  required String? now,
  required bool loaded,
  required bool challenge,
  required bool httpError,
}) {
  if (now != null && now.isNotEmpty && now != before) {
    return CloudflareOutcome.passed;
  }
  if (!loaded || challenge) return null;
  return httpError ? CloudflareOutcome.refused : CloudflareOutcome.passed;
}

/// Follows one web view through a check. Shared by the check in the
/// background and the page the user opens.
class CloudflareObserver {
  CloudflareObserver(this.url);

  final String url;
  String? _before;
  bool _ready = false;
  bool _loaded = false;
  bool _httpError = false;
  bool challenge = false;

  Future<String?> _clearance(InAppWebViewController? controller) async {
    final cookies = await CookieManager.instance(
      webViewEnvironment: webViewEnvironment,
    ).getCookies(url: WebUri(url), webViewController: controller);
    for (final cookie in cookies) {
      if (cookie.name == 'cf_clearance') return '${cookie.value}';
    }
    return null;
  }

  /// Reads the cookie the web view starts with. Call before the page loads.
  Future<void> prepare() async {
    try {
      _before = await _clearance(null);
      _ready = true;
    } catch (_) {
      // The first [poll] reads it instead.
    }
  }

  void loadStarted() {
    _loaded = false;
    _httpError = false;
  }

  void httpError(WebResourceRequest request) {
    if (request.isForMainFrame ?? false) _httpError = true;
  }

  Future<void> loadStopped(InAppWebViewController controller) async {
    try {
      // Cloudflare's own challenge page defines this; the site's pages do not.
      challenge =
          await controller.evaluateJavascript(
            source: "typeof window._cf_chl_opt !== 'undefined'",
          ) ==
          true;
    } catch (_) {
      challenge = _httpError;
    }
    _loaded = true;
  }

  Future<CloudflareOutcome?> poll(InAppWebViewController? controller) async {
    String? now;
    try {
      now = await _clearance(controller);
    } catch (_) {
      now = _before;
    }
    if (!_ready) {
      _before = now;
      _ready = true;
    }
    return judgeCloudflareCheck(
      before: _before,
      now: now,
      loaded: _loaded,
      challenge: challenge,
      httpError: _httpError,
    );
  }

  /// Hands the page's cookies and user agent to the source's own requests.
  Future<void> save(InAppWebViewController controller) async {
    final ua = await controller.evaluateJavascript(
      source: 'navigator.userAgent',
    );
    await MClient.setCookie(url, ua is String ? ua : '', controller);
  }
}

typedef CloudflareCheckRunner = Future<CloudflareOutcome> Function(String url);

/// Opens blocked pages in a web view in the background. Many challenges pass
/// by themselves there. Nothing is clicked: one that wants a person ends as
/// [CloudflareOutcome.needsPerson].
class CloudflareChecks {
  CloudflareChecks({this.maxConcurrent = 2, CloudflareCheckRunner? runner})
    : _runner = runner ?? _runWebView;

  static CloudflareChecks instance = CloudflareChecks();

  /// Each check is a whole browser page, so only a few are open at once.
  final int maxConcurrent;
  final CloudflareCheckRunner _runner;
  final _running = <String, Future<CloudflareOutcome>>{};
  final _queue = Queue<Completer<void>>();
  int _active = 0;

  /// Sources that share a host share one check.
  Future<CloudflareOutcome> check(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    if (host.isEmpty || Platform.isLinux && _runner == _runWebView) {
      return Future.value(CloudflareOutcome.refused);
    }
    return _running[host] ??= _check(url, host).whenComplete(() {
      // ignore: unawaited_futures
      _running.remove(host);
    });
  }

  Future<CloudflareOutcome> _check(String url, String host) async {
    if (_active >= maxConcurrent) {
      final turn = Completer<void>();
      _queue.add(turn);
      await turn.future;
    } else {
      _active++;
    }
    try {
      final outcome = await _runner(url);
      Logger.add(
        LoggerLevel.info,
        'Cloudflare check on $host: ${outcome.name}',
      );
      return outcome;
    } catch (e, stackTrace) {
      recordError(e, stack: stackTrace, source: 'cloudflare check');
      return CloudflareOutcome.refused;
    } finally {
      if (_queue.isEmpty) {
        _active--;
      } else {
        _queue.removeFirst().complete();
      }
    }
  }

  static const _timeout = Duration(seconds: 15);

  static Future<CloudflareOutcome> _runWebView(String url) async {
    final page = CloudflareCheckPage(url);
    await page.observer.prepare();
    HeadlessInAppWebView? headless;
    // Android's headless web view is an invisible view, and a page that is
    // told it is hidden may never finish a challenge. There the page is drawn
    // beneath the app instead, while the app is on screen to draw it.
    final beneathApp =
        Platform.isAndroid &&
        CloudflareCheckHost._mounted &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    try {
      if (beneathApp) {
        CloudflareCheckHost._pages.value = [
          ...CloudflareCheckHost._pages.value,
          page,
        ];
      } else {
        headless = HeadlessInAppWebView(
          webViewEnvironment: webViewEnvironment,
          initialUrlRequest: URLRequest(url: WebUri(url)),
          onWebViewCreated: page.created,
          onLoadStart: page.loadStarted,
          onReceivedHttpError: page.httpError,
          onLoadStop: page.loadStopped,
        );
        await headless.run();
      }
      final clock = Stopwatch()..start();
      while (clock.elapsed < _timeout) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        final controller = page.controller;
        if (controller == null) continue;
        final outcome = await page.observer.poll(controller);
        if (outcome == null) continue;
        if (outcome == CloudflareOutcome.passed) {
          await page.observer.save(controller);
        }
        return outcome;
      }
      return page.observer.challenge
          ? CloudflareOutcome.needsPerson
          : CloudflareOutcome.refused;
    } finally {
      if (beneathApp) {
        CloudflareCheckHost._pages.value = [
          for (final other in CloudflareCheckHost._pages.value)
            if (other != page) other,
        ];
      }
      try {
        await headless?.dispose();
      } catch (_) {}
    }
  }
}

/// One page being checked in the background.
class CloudflareCheckPage {
  CloudflareCheckPage(this.url) : observer = CloudflareObserver(url);

  final String url;
  final CloudflareObserver observer;
  InAppWebViewController? controller;

  void created(InAppWebViewController value) => controller = value;
  void loadStarted(InAppWebViewController _, WebUri? _) =>
      observer.loadStarted();
  void httpError(
    InAppWebViewController _,
    WebResourceRequest request,
    WebResourceResponse _,
  ) => observer.httpError(request);
  void loadStopped(InAppWebViewController value, WebUri? _) =>
      unawaited(observer.loadStopped(value));
}

/// Draws the pages being checked beneath [child], which covers them.
class CloudflareCheckHost extends StatefulWidget {
  const CloudflareCheckHost({super.key, required this.child});

  final Widget child;

  static final _pages = ValueNotifier<List<CloudflareCheckPage>>(const []);
  static bool _mounted = false;

  @override
  State<CloudflareCheckHost> createState() => _CloudflareCheckHostState();
}

class _CloudflareCheckHostState extends State<CloudflareCheckHost> {
  @override
  void initState() {
    super.initState();
    CloudflareCheckHost._mounted = true;
  }

  @override
  void dispose() {
    CloudflareCheckHost._mounted = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ExcludeFocus(
        child: ExcludeSemantics(
          child: IgnorePointer(
            child: ValueListenableBuilder(
              valueListenable: CloudflareCheckHost._pages,
              builder: (context, pages, _) => Stack(
                fit: StackFit.expand,
                children: [
                  for (final page in pages)
                    InAppWebView(
                      key: ObjectKey(page),
                      initialSettings: InAppWebViewSettings(
                        // Drawn into the app's own picture, so that the app
                        // can cover it cheaply.
                        useHybridComposition: false,
                      ),
                      initialUrlRequest: URLRequest(url: WebUri(page.url)),
                      onWebViewCreated: page.created,
                      onLoadStart: page.loadStarted,
                      onReceivedHttpError: page.httpError,
                      onLoadStop: page.loadStopped,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      widget.child,
    ],
  );
}
