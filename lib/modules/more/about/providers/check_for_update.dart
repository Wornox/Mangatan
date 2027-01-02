import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:mangayomi/services/fetch_sources_list.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/services/preview_profile.dart';
import 'package:mangayomi/utils/platform_utils.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
part 'check_for_update.g.dart';

@riverpod
class CheckForAppUpdates extends _$CheckForAppUpdates {
  @override
  bool build() =>
      settingsRepository.field((s) => s.checkForAppUpdatesProperty()) ?? true;

  void set(bool value) {
    state = value;
    settingsRepository.update((s) => s.checkForAppUpdates = value);
  }
}

/// A file of a release, and its size in bytes.
class UpdateAsset {
  final String url;
  final int size;

  const UpdateAsset(this.url, {this.size = 0});
}

/// A release newer than the running version.
class UpdateInfo {
  final String version;
  final String notes;
  final String pageUrl;
  final List<UpdateAsset> assets;
  final DateTime? publishedAt;

  const UpdateInfo({
    required this.version,
    required this.notes,
    required this.pageUrl,
    this.assets = const [],
    this.publishedAt,
  });

  bool get isPreRelease => version.contains('-');
}

/// The APK for this device: of its kind (TV or not), for the first of [abis]
/// it comes in, or any APK when none names one of them.
UpdateAsset? pickApk(
  List<UpdateAsset> assets,
  List<String> abis, {
  required bool tv,
}) {
  final apks = assets
      .where((asset) => asset.url.toLowerCase().endsWith('.apk'))
      .toList();
  final ofKind = apks
      .where((apk) => apk.url.toLowerCase().contains('android-tv') == tv)
      .toList();
  final candidates = ofKind.isNotEmpty ? ofKind : apks;
  for (final abi in abis) {
    for (final apk in candidates) {
      if (apk.url.toLowerCase().contains(abi.toLowerCase())) return apk;
    }
  }
  return candidates.firstOrNull;
}

/// Automatic update-check provider.
///
/// Respects the user's [checkForAppUpdatesProvider] preference.  Returns
/// [UpdateInfo] when a newer version exists and downloadable assets are ready,
/// `null` otherwise.
@riverpod
Future<UpdateInfo?> checkForUpdate(Ref ref) async {
  // Test builds come from Mangatan Builds, not from the releases.
  if (isPreviewBuild || !ref.read(checkForAppUpdatesProvider)) return null;
  return _getUpdateIfAvailable();
}

/// Where this fork publishes its versions. Upstream counts its own, so 1.3.6
/// there is older than 1.0.0 here.
const releasesApiUrl =
    'https://api.github.com/repos/Wornox/Mangatan/releases?per_page=30';

/// Compares the running version against the latest release.
/// Returns [UpdateInfo] when an update is available and assets for the current
/// platform are ready, or `null` when already up-to-date or assets are still building.
Future<UpdateInfo?> _getUpdateIfAvailable() async {
  final info = await PackageInfo.fromPlatform();
  if (kDebugMode) {
    log(info.data.toString());
  }
  final latest = await _fetchLatestRelease();
  if (latest == null) {
    return null;
  }
  if (compareVersions(info.version, latest.version) >= 0) {
    return null;
  }
  if (!_hasPlatformAssets(latest.assets)) {
    return null;
  }
  return latest;
}

/// Validates that release assets for the current platform are present.
/// Avoids notifying users while CI build workflows are still running.
bool _hasPlatformAssets(List<UpdateAsset> assets) {
  if (assets.isEmpty) return false;

  final assetUrls = assets.map((asset) => asset.url.toLowerCase()).toList();

  if (Platform.isAndroid) {
    if (isTv) {
      return assetUrls.any(
        (url) => url.endsWith('.apk') && url.contains('android-tv'),
      );
    }
    return assetUrls.any(
      (url) => url.endsWith('.apk') && !url.contains('android-tv'),
    );
  } else if (Platform.isIOS) {
    return assetUrls.any((url) => url.endsWith('.ipa'));
  } else if (Platform.isMacOS) {
    return assetUrls.any((url) => url.endsWith('.dmg') || url.endsWith('.pkg'));
  } else if (Platform.isWindows) {
    return assetUrls.any(
      (url) =>
          url.endsWith('.exe') ||
          url.endsWith('.msix') ||
          (url.endsWith('.zip') && url.contains('windows')),
    );
  } else if (Platform.isLinux) {
    return assetUrls.any(
      (url) =>
          url.endsWith('.appimage') ||
          url.endsWith('.deb') ||
          url.endsWith('.rpm') ||
          ((url.endsWith('.zip') || url.endsWith('.tar.gz')) &&
              url.contains('linux')),
    );
  }
  return true;
}

/// Performs an update check unconditionally, ignoring the auto-update setting.
Future<UpdateInfo?> performManualUpdateCheck() => _getUpdateIfAvailable();

Future<UpdateInfo?> _fetchLatestRelease() async {
  try {
    final http = MClient.init(reqcopyWith: {'useDartHttpClient': true});
    final res = await http.get(
      Uri.parse(releasesApiUrl),
      headers: {'Accept': 'application/vnd.github.v3+json'},
    );
    if (res.statusCode != 200) {
      if (kDebugMode) {
        log('GitHub releases check failed with status: ${res.statusCode}');
      }
      return null;
    }
    return newestRelease(jsonDecode(res.body) as List<dynamic>);
  } catch (e, st) {
    if (kDebugMode) {
      log('Error fetching latest release: $e\n$st');
    }
    return null;
  }
}

/// The newest version among GitHub's [releases], or `null` without one.
/// Versions are tagged v1.2.3 or v1.2.3-beta.1; the page of test builds, with
/// the tag "preview", is not one.
@visibleForTesting
UpdateInfo? newestRelease(List<dynamic> releases) {
  final versionTag = RegExp(r'^v(\d+(?:\.\d+)*(?:-[0-9A-Za-z.]+)?)$');
  UpdateInfo? newest;
  for (final release in releases.cast<Map<String, dynamic>>()) {
    if (release['draft'] == true) continue;
    final version = versionTag
        .firstMatch((release['tag_name'] as String?) ?? '')
        ?.group(1);
    if (version == null) continue;
    if (newest != null && compareVersions(newest.version, version) >= 0) {
      continue;
    }
    final assets = release['assets'] as List<dynamic>? ?? [];
    newest = UpdateInfo(
      version: version,
      notes: (release['body'] as String?) ?? '',
      pageUrl: (release['html_url'] as String?) ?? '',
      assets: [
        for (final asset in assets.cast<Map<String, dynamic>>())
          if (asset['browser_download_url'] case final Object url)
            UpdateAsset('$url', size: (asset['size'] as num?)?.toInt() ?? 0),
      ],
      publishedAt: DateTime.tryParse((release['published_at'] as String?) ?? '')
          ?.toLocal(),
    );
  }
  return newest;
}
