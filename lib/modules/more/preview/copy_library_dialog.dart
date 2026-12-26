import 'dart:io';
import 'dart:ui' show AppExitType;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show ServicesBinding;
import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/services/preview_library_copy.dart';
import 'package:mangayomi/services/preview_profile.dart';
import 'package:mangayomi/utils/error_toast.dart';
import 'package:shiori/shiori.dart';

// Only test builds show these, so they are in English and not in the
// translations.
const copyLibraryTitle = 'Copy my library to this preview';

/// Asks which library to copy into this test build, copies it and starts the
/// app again with it.
Future<void> showCopyLibraryDialog(BuildContext context) async {
  final profile = PreviewProfile.ofThisUser();
  final last = profile.lastSource;
  final home = Platform.environment['USERPROFILE'] ?? '';
  final source =
      (last == null ? null : LibrarySource.inFolder(Directory(last))) ??
      (home.isEmpty ? null : LibrarySource.newestIn(Directory(home)));
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        CopyLibraryDialog(profile: profile, source: source, restart: _restart),
  );
}

Future<void> _restart() async {
  await Process.start(Platform.resolvedExecutable, [
    restartedArgument,
  ], mode: ProcessStartMode.detached);
  // Stops the extension server on the way out, as closing the window does.
  await ServicesBinding.instance.exitApplication(AppExitType.cancelable);
}

class CopyLibraryDialog extends StatefulWidget {
  const CopyLibraryDialog({
    super.key,
    required this.profile,
    required this.source,
    required this.restart,
  });

  final PreviewProfile profile;
  final LibrarySource? source;
  final Future<void> Function() restart;

  @override
  State<CopyLibraryDialog> createState() => _CopyLibraryDialogState();
}

class _CopyLibraryDialogState extends State<CopyLibraryDialog> {
  late LibrarySource? _source = widget.source;
  int? _downloadsSize;
  bool _withDownloads = false;
  String? _message;

  /// Null while nothing is being copied.
  double? _progress;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _measureDownloads();
  }

  Future<void> _measureDownloads() async {
    final source = _source;
    if (source == null) return;
    try {
      final size = await source.downloadsSize();
      if (mounted && source == _source) setState(() => _downloadsSize = size);
    } catch (error, stack) {
      recordError(error, stack: stack, source: 'preview_copy');
    }
  }

  Future<void> _pickFolder() async {
    final folder = await FilePicker.getDirectoryPath();
    if (folder == null || !mounted) return;
    final source = LibrarySource.inFolder(Directory(folder));
    setState(() {
      _message = source == null ? 'There is no library in that folder.' : null;
      if (source == null) return;
      _source = source;
      _downloadsSize = null;
    });
    if (source != null) await _measureDownloads();
  }

  Future<void> _copy(LibrarySource source) async {
    setState(() {
      _message = null;
      _progress = 0;
    });
    String? message;
    try {
      await copyLibraryToPreview(
        source: source,
        profile: widget.profile,
        withDownloads: _withDownloads,
        onProgress: (copied, total) {
          final progress = total == 0 ? 1.0 : copied / total;
          // A library has thousands of small files.
          if (mounted && progress - (_progress ?? 0) >= 0.01) {
            setState(() => _progress = progress);
          }
        },
      );
      widget.profile.lastSource = source.folder.path;
    } on LibraryCopyException catch (error) {
      message = switch (error.problem) {
        LibraryCopyProblem.inUse =>
          'The app that uses this library is open. Close it and try again.',
        LibraryCopyProblem.changed =>
          'The library changed while it was being copied, so the copy was '
              'thrown away. Close the app that uses it and try again.',
      };
    } catch (error, stack) {
      recordError(error, stack: stack, source: 'preview_copy');
      message = 'The library could not be copied: $error';
    }
    if (!mounted) return;
    setState(() {
      _progress = null;
      _message = message;
      _done = message == null;
    });
  }

  Future<void> _restartApp() async {
    try {
      await widget.restart();
    } catch (error, stack) {
      recordError(error, stack: stack, source: 'preview_copy');
      if (!mounted) return;
      setState(
        () => _message = 'Close the preview and open it again to use the copy.',
      );
    }
  }

  String _size(int bytes) => bytes >= 1 << 30
      ? '${(bytes / (1 << 30)).toStringAsFixed(1)} GB'
      : '${(bytes / (1 << 20)).ceil()} MB';

  @override
  Widget build(BuildContext context) {
    final source = _source;
    final progress = _progress;
    final downloads = _downloadsSize ?? 0;
    final message = _message;
    return PopScope(
      canPop: progress == null,
      child: ShioriDialog(
        title: _done ? 'Library copied' : copyLibraryTitle,
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: ShioriSpace.s12,
            children: [
              if (_done)
                const Text(
                  'The preview has to start again to use the copy. Sync and '
                  'tracker logins were left out.',
                )
              else ...[
                Text(
                  source == null
                      ? 'No library was found. Choose the folder that holds it.'
                      : 'From ${source.folder.path}',
                ),
                const Text(
                  'Close the app that uses that library first. The copy '
                  'replaces what is in the preview now. Your own library is '
                  'only read. Sync, pairing and tracker logins are left out.',
                ),
                if (source != null && downloads > 0)
                  ShioriSwitchRow(
                    title: 'Also copy downloads',
                    subtitle: _size(downloads),
                    value: _withDownloads,
                    onChanged: progress != null
                        ? null
                        : (value) => setState(() => _withDownloads = value),
                  ),
              ],
              if (progress != null) ShioriProgressBar(value: progress),
              if (message != null)
                Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
        actions: _done
            ? [
                ShioriButton.quiet(
                  label: 'Later',
                  onPressed: () => Navigator.pop(context),
                ),
                ShioriButton(label: 'Restart now', onPressed: _restartApp),
              ]
            : [
                ShioriButton.quiet(
                  label: 'Cancel',
                  onPressed: progress != null
                      ? null
                      : () => Navigator.pop(context),
                ),
                ShioriButton.quiet(
                  label: 'Choose folder',
                  onPressed: progress != null ? null : _pickFolder,
                ),
                ShioriButton(
                  label: 'Copy',
                  onPressed: progress != null || source == null
                      ? null
                      : () => _copy(source),
                ),
              ],
      ),
    );
  }
}
