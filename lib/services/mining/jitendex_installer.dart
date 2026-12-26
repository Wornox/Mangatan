import 'package:flutter/foundation.dart';
import 'package:mangayomi/services/hoshidicts/dictionary_names.dart';
import 'package:mangayomi/services/hoshidicts/dictionary_storage.dart';
import 'package:mangayomi/services/mining/dictionary_update_service.dart';
import 'package:mangayomi/utils/platform_utils.dart';

enum JitendexPhase {
  idle,
  checking,
  downloading,
  importing,
  installed,
  upToDate,
  failed,
}

@immutable
class JitendexStatus {
  const JitendexStatus(this.phase, {this.progress, this.error});

  final JitendexPhase phase;

  /// Share downloaded, from 0 to 1, when the size is known.
  final double? progress;
  final String? error;

  bool get busy => switch (phase) {
    JitendexPhase.checking ||
    JitendexPhase.downloading ||
    JitendexPhase.importing => true,
    _ => false,
  };
}

/// Downloads the latest Jitendex and imports it, or updates the installed one.
///
/// One instance is shared by every screen with the button, so leaving a
/// screen neither stops the install nor lets a second one start.
class JitendexInstaller {
  JitendexInstaller({
    DictionaryUpdateService? service,
    Future<List<InstalledDictionary>> Function()? installed,
    bool? lowRam,
  }) : _service = service ?? DictionaryUpdateService.instance,
       _installed = installed ?? DictionaryStorage.instance.installed,
       _lowRam = lowRam ?? !isDesktop;

  static final instance = JitendexInstaller();

  /// The address Jitendex gives in its own index for its latest release.
  static final downloadUri = Uri.parse(
    'https://github.com/stephenmk/stephenmk.github.io/releases/latest/'
    'download/jitendex-yomitan.zip',
  );
  static final websiteUri = Uri.parse('https://jitendex.org');
  static final licenseUri = Uri.parse(
    'https://creativecommons.org/licenses/by-sa/4.0/',
  );
  static const _stagingName = '.jitendex-install';

  final DictionaryUpdateService _service;
  final Future<List<InstalledDictionary>> Function() _installed;
  final bool _lowRam;
  final status = ValueNotifier(const JitendexStatus(JitendexPhase.idle));

  /// The installed Jitendex, whatever its release: its title carries the date.
  static InstalledDictionary? find(Iterable<InstalledDictionary> installed) =>
      installed
          .where(
            (dictionary) => [dictionary.name, dictionary.sourceTitle].nonNulls
                .map(dictionaryIdentityKey)
                .any((key) => key == 'jitendex.org' || key == 'jitendex'),
          )
          .firstOrNull;

  Future<void> run() async {
    if (status.value.busy) return;
    status.value = const JitendexStatus(JitendexPhase.checking);
    try {
      final existing = find(await _installed());
      if (existing == null) {
        await _service.installNew(
          downloadUri,
          stagingName: _stagingName,
          lowRam: _lowRam,
          onProgress: _onProgress,
          onDownloaded: _onDownloaded,
        );
      } else {
        final update = await _service.check(existing);
        if (update.error case final error?) throw StateError(error);
        if (!update.hasUpdate) {
          status.value = const JitendexStatus(JitendexPhase.upToDate);
          return;
        }
        await _service.apply(
          update,
          lowRam: _lowRam,
          onProgress: _onProgress,
          onDownloaded: _onDownloaded,
        );
      }
      status.value = const JitendexStatus(JitendexPhase.installed);
    } catch (error) {
      status.value = JitendexStatus(
        JitendexPhase.failed,
        error: error is StateError ? error.message : '$error',
      );
    }
  }

  void _onProgress(int received, int? total) {
    final progress = total == null || total <= 0
        ? null
        : (received / total).clamp(0.0, 1.0);
    final current = status.value;
    // Whole percents are all that is shown, so rebuild only for those.
    if (current.phase == JitendexPhase.downloading &&
        _percent(current.progress) == _percent(progress)) {
      return;
    }
    status.value = JitendexStatus(
      JitendexPhase.downloading,
      progress: progress,
    );
  }

  static int? _percent(double? progress) =>
      progress == null ? null : (progress * 100).floor();

  void _onDownloaded() =>
      status.value = const JitendexStatus(JitendexPhase.importing);
}
