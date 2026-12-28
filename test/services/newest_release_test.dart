import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/more/about/providers/check_for_update.dart';
import 'package:mangayomi/services/fetch_sources_list.dart';

Map<String, dynamic> _release(String tag, {bool draft = false}) => {
  'tag_name': tag,
  'draft': draft,
  'body': 'Notes of $tag',
  'html_url': 'https://example.org/$tag',
  'published_at': '2026-12-28T10:00:00Z',
  'assets': [
    {'browser_download_url': 'https://example.org/$tag.apk', 'size': 5},
  ],
};

void main() {
  test('looks at the releases of this fork', () {
    expect(releasesApiUrl, contains('/Wornox/Mangatan/'));
  });

  test('skips the page of test builds, drafts and other tags', () {
    final newest = newestRelease([
      _release('preview'),
      _release('v2.0.0', draft: true),
      _release('sync-server-v3.0.0'),
      _release('v1.0.0'),
    ]);
    expect(newest?.version, '1.0.0');
    expect(newest?.notes, 'Notes of v1.0.0');
    expect(newest?.pageUrl, 'https://example.org/v1.0.0');
    expect(newest?.assets.single.size, 5);
  });

  test('picks the highest version in any order', () {
    final newest = newestRelease([
      _release('v1.0.0'),
      _release('v1.10.0'),
      _release('v1.9.0'),
      _release('v1.10.0-beta.1'),
    ]);
    expect(newest?.version, '1.10.0');
  });

  test('has none when only test builds are published', () {
    expect(newestRelease([_release('preview')]), isNull);
    expect(newestRelease([]), isNull);
  });

  test('extensions are checked against the upstream version', () {
    expect(compareVersions(upstreamVersion, '1.3.6'), greaterThanOrEqualTo(0));
  });
}
