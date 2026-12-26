import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/core/navigation/app_navigator.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/models/sync_preference.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/providers/sync_progress_provider.dart';
import 'package:mangayomi/providers/sync_providers.dart';
import 'package:mangayomi/services/preview_profile.dart';
import 'package:mangayomi/services/sync/sync_setup.dart';
import 'package:mangayomi/services/sync/sync_transport.dart';
import 'package:mangayomi/services/sync/sync_user_message.dart';
import 'package:mangayomi/services/sync_server.dart';
import 'package:mangayomi/modules/more/settings/sync/widgets/sync_error_details_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Whether a sync started from the navigation is running.
class ManualSyncRunning extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

final manualSyncRunningProvider = NotifierProvider<ManualSyncRunning, bool>(
  ManualSyncRunning.new,
);

/// The navigation's sync entry: a spinner while anything syncs.
class SyncNavIcon extends ConsumerWidget {
  const SyncNavIcon({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy =
        ref.watch(manualSyncRunningProvider) ||
        ref.watch(syncProgressProvider(syncId: 1)).active;
    return busy
        ? const SizedBox.square(
            dimension: 24,
            child: Padding(
              padding: EdgeInsets.all(3),
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        : const Icon(Icons.sync);
  }
}

/// What the "Sync" button of the sync settings does, run from anywhere. It
/// never fails silently: whatever keeps the sync from running is shown in a
/// dialog. A press while a sync runs does nothing.
Future<void> runManualSync(BuildContext context, WidgetRef ref) async {
  final l10n = l10nLocalizations(context)!;
  if (isPreviewBuild) return _show(l10n, previewSyncOffMessage);
  final running = ref.read(manualSyncRunningProvider.notifier);
  if (ref.read(manualSyncRunningProvider) ||
      ref.read(syncProgressProvider(syncId: 1)).active ||
      ref.read(syncServerProvider(syncId: 1).notifier).isSyncing) {
    return;
  }

  final SyncPreference preference = ref.read(synchingProvider(syncId: 1));
  if (!preference.syncOn) return _show(l10n, l10n.manual_sync_off);
  if (!syncIsSetUp(preference)) {
    return _show(l10n, l10n.manual_sync_not_set_up);
  }
  if (ref.read(restoreSyncGuardProvider)) {
    return _show(l10n, l10n.sync_restore_in_progress);
  }

  Object? failure;
  StackTrace? failureStack;
  var ran = false;
  running.set(true);
  try {
    ran = await ref
        .read(syncServerProvider(syncId: 1).notifier)
        .startSync(
          l10n,
          false,
          onFailure: (error, stack) {
            failure = error;
            failureStack = stack;
          },
        );
  } catch (error, stack) {
    failure = error;
    failureStack = stack;
  } finally {
    running.set(false);
  }
  if (ran) return;

  final error = failure;
  final native = preference.syncMode != SyncMode.chimahon;
  final message = switch (error) {
    SyncRefused(invalidRequest: true) => l10n.manual_sync_rejected(
      error.reason ?? 'HTTP ${error.status}',
    ),
    SyncRefused() => l10n.manual_sync_refused('HTTP ${error.status}'),
    // Native sync reports an unreachable server as whatever the network
    // layer threw; the Chimahon providers have messages of their own.
    _ when native => l10n.manual_sync_unreachable,
    null => l10n.sync_failed,
    _ => safeSyncUserMessage(error),
  };
  return _show(
    l10n,
    message,
    details: error == null ? null : syncErrorDetails(error, failureStack),
  );
}

/// Shown through the app's navigator: the navigation the press came from may
/// have changed shape, or gone, by the time the sync fails.
Future<void> _show(AppLocalizations l10n, String message, {String? details}) =>
    AppNavigator.showAppDialog<void>(
      (dialog) => AlertDialog(
        title: Text(l10n.manual_sync_failed_title),
        content: Text(message),
        actions: [
          if (details != null)
            TextButton(
              onPressed: () => showDialog<void>(
                context: dialog,
                builder: (_) => SyncErrorDetailsDialog(details: details),
              ),
              child: const Text('Details'),
            ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialog);
              AppNavigator.push('/sync');
            },
            child: Text(l10n.manual_sync_open_settings),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(MaterialLocalizations.of(dialog).okButtonLabel),
          ),
        ],
      ),
    );
