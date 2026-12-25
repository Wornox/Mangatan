import 'package:mangayomi/models/sync_preference.dart';

/// Whether the sync backend [preference] selects has what it needs to sync:
/// a server login or a paired host for native sync, credentials for the
/// Chimahon providers.
bool syncIsSetUp(SyncPreference preference) {
  if (preference.syncMode != SyncMode.chimahon) return preference.isConnected;
  return switch (preference.chimahonSyncProvider) {
    ChimahonSyncProvider.googleDrive => preference.googleDriveConnected,
    ChimahonSyncProvider.webDav =>
      preference.googleDriveConnected &&
          (preference.server?.isNotEmpty ?? false),
    ChimahonSyncProvider.syncYomi =>
      (preference.syncYomiApiToken?.isNotEmpty ?? false) &&
          (preference.syncYomiServer?.isNotEmpty ?? false),
  };
}
