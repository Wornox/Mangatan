// One sync at each app start, whatever "Auto sync" is set to. It never gets
// in the way: it waits for the app lock, first checks that the other end
// answers, and says nothing when it does not.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:mangayomi/models/sync_preference.dart';
import 'package:mangayomi/modules/more/settings/sync/providers/sync_connection_status_provider.dart';
import 'package:mangayomi/providers/security_state_provider.dart';
import 'package:mangayomi/providers/sync_providers.dart';
import 'package:mangayomi/services/preview_profile.dart';
import 'package:mangayomi/services/sync/sync_setup.dart';
import 'package:mangayomi/services/sync_server.dart';
import 'package:mangayomi/utils/log/logger.dart';

/// Syncs once, when sync is on, set up, and its other end can be reached.
final launchSyncProvider = Provider<Future<void> Function()>(
  (ref) =>
      () => _syncOnLaunch(ref),
);

/// Whether what [SyncPreference] syncs with answers.
final syncReachableProvider = Provider<Future<bool> Function(SyncPreference)>(
  (ref) =>
      (preference) => preference.syncMode == SyncMode.chimahon
      ? _answers(_chimahonAddress(preference))
      : _nativeConnected(ref),
);

Future<void> _syncOnLaunch(Ref ref) async {
  if (isPreviewBuild) return;
  // Read again after each wait: the user may change it meanwhile.
  bool wanted() {
    final preference = ref.read(synchingProvider(syncId: 1));
    return preference.syncOn &&
        syncIsSetUp(preference) &&
        // A restore uploads what it restored by itself.
        !ref.read(restoreSyncGuardProvider);
  }

  try {
    if (!wanted()) return;
    await _unlocked(ref);
    if (!ref.mounted || !wanted()) return;
    final preference = ref.read(synchingProvider(syncId: 1));
    if (!await ref.read(syncReachableProvider)(preference)) {
      AppLogger.log('Sync at app start skipped: the server does not answer');
      return;
    }
    if (!ref.mounted || !wanted()) return;
    await ref
        .read(syncServerProvider(syncId: 1).notifier)
        .startSync(null, true);
  } catch (error, stack) {
    AppLogger.log(
      'Sync at app start failed: $error\n$stack',
      logLevel: LogLevel.error,
    );
  }
}

/// Completes once the app lock is open, at once without one.
Future<void> _unlocked(Ref ref) async {
  final open = Completer<void>();
  final subscription = ref.listen(appUnlockedStateProvider, (_, unlocked) {
    if (unlocked && !open.isCompleted) open.complete();
  }, fireImmediately: true);
  try {
    await open.future;
  } finally {
    subscription.close();
  }
}

/// The check behind "Connected" on the sync settings screen.
Future<bool> _nativeConnected(Ref ref) async {
  final checked = Completer<bool>();
  final subscription = ref.listen(syncConnectionStateProvider(syncId: 1), (
    _,
    status,
  ) {
    if (status == SyncConnectionStatus.checking || checked.isCompleted) return;
    checked.complete(status == SyncConnectionStatus.connected);
  }, fireImmediately: true);
  try {
    return await checked.future;
  } finally {
    subscription.close();
  }
}

String _chimahonAddress(SyncPreference preference) =>
    switch (preference.chimahonSyncProvider) {
      ChimahonSyncProvider.googleDrive => 'https://www.googleapis.com',
      ChimahonSyncProvider.webDav => preference.server ?? '',
      ChimahonSyncProvider.syncYomi => preference.syncYomiServer ?? '',
    };

/// Whether anything answers at [address], be it a refusal: the request
/// carries no credentials.
Future<bool> _answers(String address) async {
  final client = http.Client();
  try {
    await client
        .head(Uri.parse(address.trim()))
        .timeout(const Duration(seconds: 6));
    return true;
  } catch (_) {
    // Unreachable is the answer here, not an error.
    return false;
  } finally {
    client.close();
  }
}
