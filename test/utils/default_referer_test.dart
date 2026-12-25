import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/http/custom_extended_image_provider.dart';
import 'package:mangayomi/utils/headers.dart';

import '../test_utils/isar_library.dart';

void main() {
  test('sends the site as Referer when there is none', () {
    expect(withDefaultReferer({'a': 'b'}, 'https://www.mangahere.cc'), {
      'a': 'b',
      'Referer': 'https://www.mangahere.cc/',
    });
    expect(withDefaultReferer({}, 'https://x.example/path/'), {
      'Referer': 'https://x.example/path/',
    });
  });

  test('keeps a Referer the extension set, however it is spelled', () {
    for (final key in ['Referer', 'referer', 'REFERER']) {
      expect(withDefaultReferer({key: 'mine'}, 'https://x.example'), {
        key: 'mine',
      });
    }
  });

  test('sends none without a web address', () {
    for (final base in [null, '', '   ', '/local/folder', 'file:///x']) {
      expect(withDefaultReferer({}, base), isEmpty, reason: '$base');
    }
  });

  test('a page\'s own Referer wins over the default', () {
    final fallback = {'Referer': 'https://x.example/'};
    expect(withDefaultRefererFrom({'referer': 'page'}, fallback), {
      'referer': 'page',
    });
    expect(withDefaultRefererFrom({}, fallback), fallback);
  });

  test('an image is another one once it gets a Referer', () {
    final without = CustomExtendedNetworkImageProvider('https://x/c.jpg');
    final withIt = CustomExtendedNetworkImageProvider(
      'https://x/c.jpg',
      headers: {'Referer': 'https://x/'},
    );
    expect(withIt, isNot(without));
    expect(
      CustomExtendedNetworkImageProvider(
        'https://x/c.jpg',
        headers: {'Referer': 'https://x/', 'cookie': 'changed'},
      ),
      withIt,
    );
  });

  group('an installed source', () {
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      await Isar.initializeIsarCore(
        libraries: {Abi.current(): await isarTestLibraryPath()},
      );
      final directory = Directory.systemTemp.createTempSync('referer');
      isar = await Isar.open(
        appIsarSchemas,
        directory: directory.path,
        name: 'referer',
      );
      isar.writeTxnSync(() {
        isar.settings.putSync(Settings());
        isar.sources.putSync(
          Source(
            name: 'S',
            lang: 'en',
            baseUrl: 'https://www.mangahere.cc',
            sourceCode: '',
            isAdded: true,
          )..id = 7,
        );
      });
    });

    test('gives covers a Referer, but not a tracker\'s', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      Map<String, String> headers({bool defaultReferer = true}) =>
          container.read(
            headersProvider(
              source: 'S',
              lang: 'en',
              sourceId: 7,
              defaultReferer: defaultReferer,
            ),
          );

      expect(headers()['Referer'], 'https://www.mangahere.cc/');
      expect(headers(defaultReferer: false), isNot(contains('Referer')));
    });
  });
}
