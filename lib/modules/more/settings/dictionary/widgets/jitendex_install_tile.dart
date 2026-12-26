import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/services/mining/jitendex_installer.dart';
import 'package:url_launcher/url_launcher.dart';

/// Installs or updates Jitendex in one tap, with the credit its licence asks
/// for.
class JitendexInstallTile extends StatefulWidget {
  const JitendexInstallTile({
    super.key,
    required this.installed,
    required this.onInstalled,
    this.enabled = true,
    this.installer,
  });

  /// Whether Jitendex is among the dictionaries already.
  final bool installed;

  /// Called when an install or update finishes while this is on screen.
  final VoidCallback onInstalled;
  final bool enabled;

  @visibleForTesting
  final JitendexInstaller? installer;

  @override
  State<JitendexInstallTile> createState() => _JitendexInstallTileState();
}

class _JitendexInstallTileState extends State<JitendexInstallTile> {
  late final JitendexInstaller _installer =
      widget.installer ?? JitendexInstaller.instance;

  @override
  void initState() {
    super.initState();
    _installer.status.addListener(_statusChanged);
  }

  @override
  void dispose() {
    _installer.status.removeListener(_statusChanged);
    super.dispose();
  }

  void _statusChanged() {
    if (!mounted) return;
    setState(() {});
    if (_installer.status.value.phase == JitendexPhase.installed) {
      widget.onInstalled();
    }
  }

  void _open(Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final status = _installer.status.value;
    final progress = status.progress;
    final idleText = widget.installed
        ? l10n.jitendex_check_update
        : l10n.jitendex_description;
    final text = switch (status.phase) {
      JitendexPhase.idle => idleText,
      JitendexPhase.checking => l10n.jitendex_checking,
      JitendexPhase.downloading =>
        progress == null
            ? l10n.jitendex_downloading
            : l10n.jitendex_downloading_percent((progress * 100).floor()),
      JitendexPhase.importing => l10n.jitendex_importing,
      // Removed again since: offer the download as before.
      JitendexPhase.installed =>
        widget.installed ? l10n.jitendex_installed : idleText,
      JitendexPhase.upToDate =>
        widget.installed ? l10n.jitendex_up_to_date : idleText,
      JitendexPhase.failed => l10n.jitendex_failed(status.error ?? ''),
    };
    final failed = status.phase == JitendexPhase.failed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: const Icon(Icons.translate),
          title: Text(widget.installed ? 'Jitendex' : l10n.jitendex_download),
          subtitle: Text(
            text,
            style: failed ? TextStyle(color: theme.colorScheme.error) : null,
          ),
          trailing: status.busy
              ? SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 2,
                  ),
                )
              : Icon(widget.installed ? Icons.refresh : Icons.download),
          onTap: widget.enabled && !status.busy ? _installer.run : null,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            l10n.jitendex_attribution,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Wrap(
            children: [
              TextButton(
                onPressed: () => _open(JitendexInstaller.websiteUri),
                child: Text(l10n.jitendex_website),
              ),
              TextButton(
                onPressed: () => _open(JitendexInstaller.licenseUri),
                child: Text(l10n.jitendex_license),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
