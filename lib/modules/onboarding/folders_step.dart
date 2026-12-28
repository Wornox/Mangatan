import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/auto_backup.dart';
import 'package:mangayomi/modules/more/settings/downloads/providers/downloads_state_provider.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:mangayomi/services/app_folders.dart';
import 'package:mangayomi/services/extension_server_folder.dart';
import 'package:mangayomi/services/m_extension_server.dart';
import 'package:mangayomi/utils/error_toast.dart';
import 'package:mangayomi/utils/platform_utils.dart';
import 'package:mangayomi/utils/restart_app.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

/// Where the app keeps its things, on the welcome screen.
///
/// Every choice applies at once. Only the data folder needs the app to start
/// again, because the library in it is already open.
class FoldersStep extends ConsumerStatefulWidget {
  const FoldersStep({super.key, this.restart = restartApp});

  final Future<void> Function() restart;

  @override
  ConsumerState<FoldersStep> createState() => _FoldersStepState();
}

class _FoldersStepState extends ConsumerState<FoldersStep> {
  /// The folders in use, and whether the user chose them.
  (String, bool)? _data;
  (String, bool)? _server;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    try {
      final storage = StorageProvider();
      (String, bool)? data;
      (String, bool)? server;
      if (AppFolders.canMoveData) {
        final folders = await AppFolders.load();
        final folder = await storage.getDefaultDirectory();
        data = (folder!.path, folders.data != null);
      }
      if (isDesktop) {
        final folders = await AppFolders.load();
        final folder = await storage.getExtensionServerDirectory();
        server = (folder.path, folders.extensionServer != null);
      }
      if (!mounted) return;
      setState(() {
        _data = data;
        _server = server;
      });
    } catch (error, stack) {
      recordError(error, stack: stack, source: 'welcome_folders');
    }
  }

  Future<String?> _pick() => FilePicker.getDirectoryPath(
    linuxOptions: const LinuxOptions(lockParentWindow: true),
  );

  /// Runs [change] with the controls off, and says what went wrong.
  Future<void> _change(Future<void> Function() change) async {
    final l10n = l10nLocalizations(context)!;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? message;
    try {
      await change();
    } on DataFolderException catch (error) {
      message = switch (error.problem) {
        DataFolderProblem.notWritable => l10n.onboarding_folder_not_writable,
        DataFolderProblem.insideApp => l10n.onboarding_folder_inside_app,
        // Only test builds say this, so it is not translated.
        DataFolderProblem.otherLibrary =>
          'That folder holds the library of another app. A preview does not '
              'open it. Choose an empty folder.',
      };
    } catch (error, stack) {
      recordError(error, stack: stack, source: 'welcome_folders');
      message = l10n.onboarding_folder_not_writable;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = message;
    });
  }

  Future<void> _setData(String? picked) => _change(() async {
    final current = _data!;
    final folder = picked == null ? null : AppFolders.prepareData(picked);
    if (folder == current.$1 || (folder == null && !current.$2)) return;
    if (!await _confirmRestart(folder)) return;
    (await AppFolders.load()).setData(
      folder,
      carry: settingsRepository.current,
    );
    await widget.restart();
  });

  Future<bool> _confirmRestart(String? folder) async {
    final l10n = l10nLocalizations(context)!;
    final found = folder != null && AppFolders.hasLibrary(folder);
    return await showDialog<bool>(
          context: context,
          builder: (context) => ShioriDialog(
            title: l10n.onboarding_data_restart_title,
            content: SizedBox(
              width: 420,
              child: Text(
                [
                  ?folder,
                  if (folder == null)
                    l10n.onboarding_data_default
                  else if (found)
                    l10n.onboarding_data_found
                  else
                    l10n.onboarding_data_new,
                  l10n.onboarding_data_kept,
                ].join('\n\n'),
              ),
            ),
            actions: [
              ShioriButton.quiet(
                label: l10n.cancel,
                onPressed: () => Navigator.pop(context, false),
              ),
              ShioriButton(
                label: l10n.onboarding_data_restart,
                onPressed: () => Navigator.pop(context, true),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _setServer(String? picked) => _change(() async {
    await useExtensionServerFolder(
      MExtensionServerPlatform(ref),
      picked == null ? null : AppFolders.prepareExtensionServer(picked),
    );
    await _read();
  });

  @override
  Widget build(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final downloads = ref.watch(downloadLocationStateProvider);
    final backups = ref.watch(autoBackupLocationStateProvider);
    final error = _error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_data case (final path, final chosen))
          _row(
            l10n,
            icon: Symbols.database_rounded,
            title: l10n.onboarding_data_folder,
            path: path,
            chosen: chosen,
            set: _setData,
          ),
        _row(
          l10n,
          icon: Symbols.download_rounded,
          title: l10n.download_location,
          path: downloads.$2.isEmpty ? downloads.$1 : downloads.$2,
          chosen: downloads.$2.isNotEmpty,
          set: (path) async =>
              ref.read(downloadLocationStateProvider.notifier).set(path ?? ''),
        ),
        _row(
          l10n,
          icon: Symbols.settings_backup_restore_rounded,
          title: l10n.backup_location,
          path: backups.$2.isEmpty ? backups.$1 : backups.$2,
          chosen: backups.$2.isNotEmpty,
          set: (path) async => ref
              .read(autoBackupLocationStateProvider.notifier)
              .set(path ?? ''),
        ),
        if (_server case (final path, final chosen))
          _row(
            l10n,
            icon: Symbols.extension_rounded,
            title: l10n.onboarding_server_folder,
            path: path,
            chosen: chosen,
            set: _setServer,
          ),
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(
            error,
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    );
  }

  Widget _row(
    AppLocalizations l10n, {
    required IconData icon,
    required String title,
    required String path,
    required bool chosen,
    required Future<void> Function(String? path) set,
  }) => ListTile(
    contentPadding: const EdgeInsetsDirectional.only(start: 8),
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(path),
    enabled: !_busy,
    onTap: () async {
      final picked = await _pick();
      if (picked != null && picked.isNotEmpty && mounted) await set(picked);
    },
    trailing: chosen
        ? IconButton(
            tooltip: l10n.onboarding_folder_default,
            icon: const Icon(Symbols.undo_rounded),
            onPressed: _busy ? null : () => set(null),
          )
        : const Padding(
            padding: EdgeInsets.all(8),
            child: Icon(Symbols.folder_open_rounded),
          ),
  );
}
