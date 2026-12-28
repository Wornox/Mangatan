import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/services/http/cloudflare_check.dart';
import 'package:mangayomi/utils/log/logger.dart';

void main() {
  group('judgeCloudflareCheck', () {
    CloudflareOutcome? judge({
      String? before,
      String? now,
      bool loaded = true,
      bool challenge = false,
      int? status,
      bool outOfPatience = false,
    }) => judgeCloudflareCheck(
      before: before,
      now: now,
      loaded: loaded,
      challenge: challenge,
      status: status,
      outOfPatience: outOfPatience,
    );

    test('an old clearance cookie is not a pass', () {
      for (final loaded in [true, false]) {
        expect(
          judge(
            before: 'old',
            now: 'old',
            loaded: loaded,
            challenge: true,
            outOfPatience: true,
          ),
          isNull,
        );
      }
    });

    test('after a new clearance cookie the next page decides', () {
      expect(judge(before: 'old', now: 'new', challenge: true), isNull);
      expect(judge(now: 'new', status: 200), CloudflareOutcome.passed);
      expect(judge(now: 'new', status: 403), CloudflareOutcome.refused);
      expect(
        judge(now: 'new', loaded: false, outOfPatience: true),
        CloudflareOutcome.passed,
      );
    });

    test('a page without a challenge is told apart by its status', () {
      expect(judge(), CloudflareOutcome.passed);
      expect(judge(status: 200), CloudflareOutcome.passed);
      expect(judge(status: 403), CloudflareOutcome.refused);
      expect(judge(status: 404), CloudflareOutcome.pageMissing);
    });
  });

  // On a phone, pages showing 403 and 404 were counted as passed. An error
  // reported before the page is said to start used to be forgotten.
  test('keeps an error reported before the page starts', () async {
    final observer = CloudflareObserver('https://blocked.test/')
      ..httpError(
        WebResourceRequest(
          url: WebUri('https://blocked.test/'),
          isForMainFrame: true,
        ),
        WebResourceResponse(statusCode: 403),
      )
      ..loadStarted();
    expect(observer.errorStatus, 403);
    observer.httpError(
      WebResourceRequest(
        url: WebUri('https://blocked.test/image'),
        isForMainFrame: false,
      ),
      WebResourceResponse(statusCode: 404),
    );
    expect(observer.errorStatus, 403);
  });

  group('CloudflareChecks', () {
    test('runs two at a time and shares one check per host', () async {
      final running = <String, Completer<CloudflareOutcome>>{};
      final checks = CloudflareChecks(
        runner: (url) => (running[url] = Completer()).future,
      );
      final a = checks.check('https://a.test/1');
      final again = checks.check('https://a.test/2');
      final b = checks.check('https://b.test/');
      final c = checks.check('https://c.test/');
      await pumpEventQueue();
      expect(running.keys, ['https://a.test/1', 'https://b.test/']);

      running['https://a.test/1']!.complete(CloudflareOutcome.passed);
      expect(await a, CloudflareOutcome.passed);
      // What Share logs takes.
      expect(
        AppLogger.snapshot(),
        contains('Cloudflare check on a.test: passed'),
      );
      expect(await again, CloudflareOutcome.passed);
      await pumpEventQueue();
      expect(running.keys, contains('https://c.test/'));

      // A failing check gives its place back too.
      running['https://b.test/']!.completeError(StateError('no web view'));
      expect(await b, CloudflareOutcome.unreachable);
      running['https://c.test/']!.complete(CloudflareOutcome.needsPerson);
      expect(await c, CloudflareOutcome.needsPerson);

      final later = checks.check('https://a.test/1');
      await pumpEventQueue();
      running['https://a.test/1']!.complete(CloudflareOutcome.refused);
      expect(await later, CloudflareOutcome.refused);
    });
  });
}
