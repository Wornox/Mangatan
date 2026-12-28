import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/utils/constant.dart';

void main() {
  test('a desktop verification redirect only saves on a source host', () {
    Uri? target(String? address) =>
        MClient.sourceCookieLocation('https://reader.example/title', address);
    expect(
      target('https://www.reader.example/done')?.host,
      'www.reader.example',
    );
    expect(target('https://login.other.example'), isNull);
    expect(target('https://reader.example.other.example'), isNull);
    expect(target('http://reader.example'), isNull);
    expect(target('https://user@reader.example'), isNull);
    expect(target('about:blank'), isNull);
    expect(target(null), isNull);
  });

  test(
    'WebView cookies match source subdomains and exclude unrelated hosts',
    () {
      final saved = [
        MCookie()
          ..host = 'reader.example'
          ..cookie = 'session=example',
      ];
      Map<String, String> headers(String host) =>
          MClient.getCookiesPref('https://$host/chapter', cookiesList: saved);

      expect(headers('api.reader.example')['cookie'], 'session=example');
      expect(headers('reader.example')['cookie'], 'session=example');
      expect(headers('otherreader.example'), isEmpty);
      expect(headers('reader.example.other.test'), isEmpty);
      expect(MClient.removeCookiesForHost(saved, 'otherreader.example'), saved);
    },
  );

  group('default extension user agent', () {
    test('is added even when the site has no saved cookie', () {
      final request = http.Request(
        'GET',
        Uri.parse('https://source.example/popular'),
      );

      applyStoredRequestHeaders(
        request,
        cookieHeaders: const {},
        userAgent: 'Mangayomi browser',
        useDefaultUserAgent: true,
      );

      expect(request.headers[HttpHeaders.userAgentHeader], 'Mangayomi browser');
    });

    test('repairs a user agent previously saved with JSON quotes', () {
      final request = http.Request(
        'GET',
        Uri.parse('https://source.example/popular'),
      );

      applyStoredRequestHeaders(
        request,
        cookieHeaders: const {},
        userAgent: '"Mozilla/5.0 (X11; Linux x86_64)"',
        useDefaultUserAgent: true,
      );

      expect(
        request.headers[HttpHeaders.userAgentHeader],
        'Mozilla/5.0 (X11; Linux x86_64)',
      );
    });

    test('preserves a source-specific user agent', () {
      final request = http.Request(
        'GET',
        Uri.parse('https://source.example/video'),
      )..headers['User-Agent'] = 'Source-specific browser';

      applyStoredRequestHeaders(
        request,
        cookieHeaders: const {},
        userAgent: 'Mangayomi browser',
        useDefaultUserAgent: true,
      );

      expect(request.headers['User-Agent'], 'Source-specific browser');
      expect(request.headers, hasLength(1));
    });

    test('does not add an empty configured value', () {
      final request = http.Request(
        'GET',
        Uri.parse('https://source.example/popular'),
      );

      applyStoredRequestHeaders(
        request,
        cookieHeaders: const {},
        userAgent: '  ',
        useDefaultUserAgent: true,
      );

      expect(request.headers, isEmpty);
    });

    test('does not affect non-source traffic without a matching cookie', () {
      final request = http.Request(
        'GET',
        Uri.parse('https://api.example/account'),
      );

      applyStoredRequestHeaders(
        request,
        cookieHeaders: const {},
        userAgent: 'Mangayomi browser',
        useDefaultUserAgent: false,
      );

      expect(request.headers, isEmpty);
    });

    test('keeps cookie and matching user agent together', () {
      final request = http.Request(
        'GET',
        Uri.parse('https://source.example/popular'),
      );

      applyStoredRequestHeaders(
        request,
        cookieHeaders: const {HttpHeaders.cookieHeader: 'clearance=token'},
        userAgent: 'Matching browser',
        useDefaultUserAgent: false,
      );

      expect(request.headers[HttpHeaders.cookieHeader], 'clearance=token');
      expect(request.headers[HttpHeaders.userAgentHeader], 'Matching browser');
    });

    test('treats a quoted whitespace value as empty', () {
      final request = http.Request(
        'GET',
        Uri.parse('https://source.example/popular'),
      );

      applyStoredRequestHeaders(
        request,
        cookieHeaders: const {},
        userAgent: '"   "',
        useDefaultUserAgent: true,
      );

      expect(request.headers, isEmpty);
    });
  });

  test('a moved site is told from a redirect to another page', () {
    String? moved(String asked, String? shown) =>
        MClient.movedPage(asked, shown)?.host;
    const asked = 'https://old.test/?s=mr+zombie&page=1';

    expect(moved(asked, 'https://new.test//?s=mr%20zombie&page=1'), 'new.test');
    expect(
      moved(
        '$asked&author=&genres[]=1',
        'https://new.test/?s=mr+zombie&page=1&genres%5B%5D=1&__cf_chl_tk=x',
      ),
      'new.test',
    );
    expect(moved(asked, 'https://new.test//?s=mr+zombie'), 'new.test');
    expect(moved(asked, 'https://new.test/?s=other&page=1'), isNull);
    expect(moved(asked, asked), isNull);
    expect(moved(asked, 'https://new.test/login'), isNull);
    expect(moved(asked, 'https://new.test/'), isNull);
    expect(moved(asked, 'http://new.test/?s=mr+zombie&page=1'), isNull);
    expect(moved(asked, 'null'), isNull);
  });

  test('requests follow a site that moved, without credentials', () async {
    MClient.noteMoved('before.test', 'after.test');
    http.BaseRequest request([Map<String, String> headers = const {}]) =>
        http.Request('POST', Uri.parse('https://before.test/a?b=c'))
          ..body = 'text'
          ..headers.addAll(headers);

    final sent = await MCookieManager(
      null,
    ).interceptRequest(request: request({'Referer': 'https://before.test/'}));
    expect('${sent.url}', 'https://after.test/a?b=c');
    expect((sent as http.Request).body, 'text');
    expect(sent.headers['Referer'], 'https://before.test/');

    for (final own in ['Cookie', 'Authorization']) {
      expect(followMove(request({own: 'x'})).url.host, 'before.test');
    }
  });

  test('a clearance goes with the user agent it was given to', () {
    String? sentWith(String cookie) {
      final request = http.Request('GET', Uri.parse('https://source.example/'))
        ..headers['User-Agent'] = 'Source browser';
      applyStoredRequestHeaders(
        request,
        cookieHeaders: {HttpHeaders.cookieHeader: cookie},
        userAgent: 'Checked browser',
        useDefaultUserAgent: false,
      );
      expect(request.headers[HttpHeaders.cookieHeader], cookie);
      return request.headers[HttpHeaders.userAgentHeader];
    }

    expect(sentWith('cf_clearance=token'), 'Checked browser');
    expect(sentWith('session=token'), 'Source browser');
  });

  test('a site that let the web view in gets its user agent', () async {
    Future<String?> sentTo(String url) async {
      final request = await MCookieManager(null)
          .interceptRequest(request: http.Request('GET', Uri.parse(url)));
      return request.headers[HttpHeaders.userAgentHeader];
    }

    MClient.noteOpenToBrowser('https://open.test/search?q=1');
    expect(await sentTo('https://open.test/other'), defaultUserAgent);
    expect(await sentTo('https://api.open.test/'), defaultUserAgent);
    expect(await sentTo('https://elsewhere.test/'), isNull);
  });
}
