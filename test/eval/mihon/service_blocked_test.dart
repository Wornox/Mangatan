import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/eval/mihon/bridge_http_client.dart';
import 'package:mangayomi/eval/mihon/service.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/http/cloudflare_check.dart';

/// The bridge answers a blocked site with HTTP 403 itself. That used to end as
/// a plain error before the automatic check was ever tried.
void main() {
  final original = CloudflareChecks.instance;
  tearDown(() => CloudflareChecks.instance = original);

  http.Response blocked() =>
      http.Response(jsonEncode({'error': 'HTTP error 403', 'code': 403}), 403);
  http.Response page() => http.Response(
    jsonEncode({
      'mangas': [
        {'title': 'Found', 'url': '/found'},
      ],
      'hasNextPage': false,
    }),
    200,
  );

  MihonExtensionService service(List<http.Response> answers) =>
      MihonExtensionService(
        Source(
          name: 'Blocked',
          baseUrl: 'https://blocked.test',
          sourceCode: 'apk',
          itemType: ItemType.manga,
        ),
        'http://127.0.0.1:1',
        client: MockClient((_) async => answers.removeAt(0)),
        requestHeaders: const {},
      );

  test('asks again after the check passes', () async {
    final checked = <String>[];
    CloudflareChecks.instance = CloudflareChecks(
      runner: (url) async {
        checked.add(url);
        return CloudflareOutcome.passed;
      },
    );
    final pages = await service([blocked(), page()]).getPopular(1);
    expect(checked, ['https://blocked.test']);
    expect(pages.list.single.name, 'Found');
  });

  test('says how the check ended when it did not help', () async {
    for (final (outcome, answers) in [
      (CloudflareOutcome.needsPerson, [blocked()]),
      (CloudflareOutcome.passed, [blocked(), blocked()]),
    ]) {
      CloudflareChecks.instance = CloudflareChecks(
        runner: (_) async => outcome,
      );
      await expectLater(
        service(answers).getPopular(1),
        throwsA(
          isA<SourceBlockedException>().having(
            (e) => e.outcome,
            'outcome',
            outcome,
          ),
        ),
      );
    }
  });

  test('a refusal by the bridge itself starts no check', () async {
    CloudflareChecks.instance = CloudflareChecks(
      runner: (_) => fail('no check expected'),
    );
    await expectLater(
      service([http.Response('denied', 403)]).getPopular(1),
      throwsA(isA<MihonBridgeResponseException>()),
    );
  });
}
