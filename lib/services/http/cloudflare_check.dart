import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:mangayomi/services/http/cf_proxy_store.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/utils/error_toast.dart';
import 'package:mangayomi/utils/log/logger.dart';

/// How opening a blocked page in a web view ended.
enum CloudflareOutcome {
  /// The page opened, and its cookies are saved for the source's requests.
  passed,

  /// A challenge was still on the page when the time ran out.
  needsPerson,

  /// The page answered without a challenge, but the site does not have it.
  /// Its cookies are saved all the same.
  pageMissing,

  /// The site refused the browser too, without offering a challenge.
  refused,

  /// The page did not open in time.
  unreachable,
}

extension CloudflareOutcomeCookies on CloudflareOutcome {
  /// The site let the browser in, so asking again with its cookies can help.
  bool get keepsCookies =>
      this == CloudflareOutcome.passed || this == CloudflareOutcome.pageMissing;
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

/// A site answered with an error status and its source made nothing of it.
class SiteErrorException implements Exception {
  const SiteErrorException(this.statusCode);

  final int statusCode;

  @override
  String toString() => 'The site answered with an error (HTTP $statusCode).';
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

  /// The last error status of these hosts that is not a block.
  int? errorStatus;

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

  /// Notes that [url]'s site is busy or broken. Extensions often read its error
  /// page as a page without titles.
  static void noteError(String url, int statusCode) {
    for (final deferral in _covering(url)) {
      deferral.errorStatus = statusCode;
    }
  }

  static List<ChallengeDeferral> _covering(String url) {
    // A configured bypass proxy answers by itself, without a web view.
    if (_open.isEmpty || CfProxyStore.url.trim().isNotEmpty) return const [];
    final host = Uri.tryParse(url)?.host ?? '';
    return [
      for (final deferral in _open)
        if (deferral.hosts.any(
          (h) =>
              MClient.hostsMatch(h, host) ||
              MClient.hostsMatch(MClient.currentHost(h), host),
        ))
          deferral,
    ];
  }
}

/// Decides from what a web view has shown so far whether a check is over.
/// Null while it is not.
///
/// [before] and [now] are the `cf_clearance` cookie. One left from an earlier
/// check is no sign of a pass: it is still there when it has stopped working.
/// A new one is, but the page that follows it tells more, so that is waited
/// for until [outOfPatience]. [status] is that page's HTTP status.
@visibleForTesting
CloudflareOutcome? judgeCloudflareCheck({
  required String? before,
  required String? now,
  required bool loaded,
  required bool challenge,
  required int? status,
  bool outOfPatience = false,
}) {
  if (!loaded || challenge) {
    final cleared = now != null && now.isNotEmpty && now != before;
    return cleared && outOfPatience ? CloudflareOutcome.passed : null;
  }
  return switch (status) {
    null || < 400 => CloudflareOutcome.passed,
    404 || 410 => CloudflareOutcome.pageMissing,
    _ => CloudflareOutcome.refused,
  };
}

/// Follows one web view through a check. Shared by the check in the
/// background and the page the user opens.
class CloudflareObserver {
  CloudflareObserver(this.url);

  /// How long the page after a passed challenge may take to load.
  static const _patience = Duration(seconds: 5);

  final String url;
  String? _before;
  bool _ready = false;
  bool _loaded = false;
  @visibleForTesting
  int? errorStatus;
  int? _status;
  Stopwatch? _cleared;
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

  void loadStarted() => _loaded = false;

  /// May come before or after [loadStarted] for the same page, so it is kept
  /// until that page has loaded.
  void httpError(WebResourceRequest request, WebResourceResponse response) {
    if (request.isForMainFrame ?? false) {
      errorStatus = response.statusCode ?? 400;
    }
  }

  /// Looks for a challenge on the page as it is now. Also of use on a page
  /// that never finished loading: one can stop at its challenge.
  Future<void> readChallenge(InAppWebViewController controller) async {
    // Cloudflare's own challenge page defines this; the site's pages do not.
    challenge =
        await controller.evaluateJavascript(
          source: "typeof window._cf_chl_opt !== 'undefined'",
        ) ==
        true;
  }

  Future<void> loadStopped(InAppWebViewController controller) async {
    var status = errorStatus;
    errorStatus = null;
    try {
      await readChallenge(controller);
    } catch (_) {
      challenge = status != null;
    }
    try {
      // The page's own record of its status, where the web view keeps one.
      final own = await controller.evaluateJavascript(
        source:
            "(performance.getEntriesByType('navigation')[0] || {})"
            ".responseStatus || 0",
      );
      if (own is num && own > 0) status = own.toInt();
    } catch (_) {}
    _status = status;
    _loaded = true;
  }

  /// Takes a page as loaded once its text is there. Advertisements can keep
  /// one loading for longer than a check may take.
  Future<void> _readUnfinished(InAppWebViewController controller) async {
    try {
      final readable = await controller.evaluateJavascript(
        source:
            "location.protocol.startsWith('http') && "
            "document.readyState !== 'loading' && "
            "document.body !== null && document.body.childElementCount > 0",
      );
      if (readable != true || _loaded) return;
      final status = errorStatus;
      await loadStopped(controller);
      // The page may still report its own end.
      errorStatus = status;
    } catch (_) {
      // Between two pages. The next poll looks again.
    }
  }

  Future<CloudflareOutcome?> poll(InAppWebViewController? controller) async {
    if (!_loaded && controller != null) await _readUnfinished(controller);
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
    if (now != null && now != _before) _cleared ??= Stopwatch()..start();
    return judgeCloudflareCheck(
      before: _before,
      now: now,
      loaded: _loaded,
      challenge: challenge,
      status: _status,
      outOfPatience: (_cleared?.elapsed ?? Duration.zero) > _patience,
    );
  }

  /// Hands the page's cookies and user agent to the source's own requests.
  Future<void> save(InAppWebViewController controller) async {
    final ua = await controller.evaluateJavascript(
      source: 'navigator.userAgent',
    );
    final agent = ua is String ? ua : '';
    await MClient.setCookie(url, agent, controller);
    MClient.noteOpenToBrowser(url);
    final shown = '${await controller.getUrl()}';
    final moved = MClient.noteShownPage(url, shown);
    if (moved != null) await MClient.setCookie('$moved', agent, controller);
    // The host only: the rest of the address can hold what was searched.
    AppLogger.log(
      'Page of ${Uri.parse(url).host} opened at ${Uri.tryParse(shown)?.host}, '
      'clearance: ${MClient.getCookiesPref('${moved ?? url}').values.any((cookie) => cookie.contains('cf_clearance='))}',
    );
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
      AppLogger.log('Cloudflare check on $host: ${outcome.name}');
      return outcome;
    } catch (e, stackTrace) {
      recordError(e, stack: stackTrace, source: 'cloudflare check');
      return CloudflareOutcome.unreachable;
    } finally {
      if (_queue.isEmpty) {
        _active--;
      } else {
        _queue.removeFirst().complete();
      }
    }
  }

  static const _timeout = Duration(seconds: 15);

  /// How long one call to the web view may take. Android can leave a call
  /// unanswered, and a check that never ends would block those in the queue.
  static const _callTimeout = Duration(seconds: 5);

  static Future<CloudflareOutcome> _runWebView(String url) async {
    final page = CloudflareCheckPage(url);
    await page.observer.prepare().timeout(_callTimeout);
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
        await headless.run().timeout(_timeout);
      }
      final clock = Stopwatch()..start();
      while (clock.elapsed < _timeout) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        final controller = page.controller;
        if (controller == null) continue;
        final outcome = await page.observer
            .poll(controller)
            .timeout(_callTimeout, onTimeout: () => null);
        if (outcome == null) continue;
        if (outcome.keepsCookies) {
          await page.observer.save(controller).timeout(_callTimeout);
        }
        return outcome;
      }
      if (page.controller case final controller?) {
        try {
          await page.observer
              .readChallenge(controller)
              .timeout(const Duration(seconds: 2));
        } catch (_) {
          // What the page showed last still stands.
        }
      }
      return page.observer.challenge
          ? CloudflareOutcome.needsPerson
          : CloudflareOutcome.unreachable;
    } finally {
      if (beneathApp) {
        CloudflareCheckHost._pages.value = [
          for (final other in CloudflareCheckHost._pages.value)
            if (other != page) other,
        ];
      }
      try {
        await headless?.dispose().timeout(_callTimeout);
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
    WebResourceResponse response,
  ) => observer.httpError(request, response);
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
