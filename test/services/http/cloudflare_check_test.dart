import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/services/http/cloudflare_check.dart';

void main() {
  group('judgeCloudflareCheck', () {
    CloudflareOutcome? judge({
      String? before,
      String? now,
      bool loaded = true,
      bool challenge = false,
      bool httpError = false,
    }) => judgeCloudflareCheck(
      before: before,
      now: now,
      loaded: loaded,
      challenge: challenge,
      httpError: httpError,
    );

    test('an old clearance cookie is not a pass', () {
      expect(
        judge(before: 'old', now: 'old', challenge: true, httpError: true),
        isNull,
      );
      expect(judge(before: 'old', now: 'old', loaded: false), isNull);
    });

    test('a new clearance cookie is a pass', () {
      expect(
        judge(before: 'old', now: 'new', challenge: true),
        CloudflareOutcome.passed,
      );
      expect(judge(now: 'new', loaded: false), CloudflareOutcome.passed);
    });

    test('a page that opens is a pass, one that errors is refused', () {
      expect(judge(), CloudflareOutcome.passed);
      expect(judge(httpError: true), CloudflareOutcome.refused);
    });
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
      expect(await again, CloudflareOutcome.passed);
      await pumpEventQueue();
      expect(running.keys, contains('https://c.test/'));

      // A failing check gives its place back too.
      running['https://b.test/']!.completeError(StateError('no web view'));
      expect(await b, CloudflareOutcome.refused);
      running['https://c.test/']!.complete(CloudflareOutcome.needsPerson);
      expect(await c, CloudflareOutcome.needsPerson);

      final later = checks.check('https://a.test/1');
      await pumpEventQueue();
      running['https://a.test/1']!.complete(CloudflareOutcome.refused);
      expect(await later, CloudflareOutcome.refused);
    });
  });
}
