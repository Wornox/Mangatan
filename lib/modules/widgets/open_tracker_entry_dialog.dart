import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/modules/widgets/tracker_logo.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/services/discovery/tracker_entry_link.dart';
import 'package:mangayomi/services/external_browser.dart';
import 'package:mangayomi/utils/constant.dart';
import 'package:mangayomi/eval/model/m_bridge.dart';
import 'package:shiori/shiori.dart';

/// Lets the person pick a tracker, then opens [entry]'s page on its site in
/// the browser. No tracker has to be logged in for that.
Future<void> showOpenTrackerEntryDialog(
  BuildContext context,
  TrackerEntry entry,
) => showDialog<void>(
  context: context,
  builder: (_) => OpenTrackerEntryDialog(entry: entry),
);

class OpenTrackerEntryDialog extends StatefulWidget {
  const OpenTrackerEntryDialog({
    super.key,
    required this.entry,
    this.linker = const TrackerEntryLinker(),
    this.open = ExternalBrowser.open,
  });

  final TrackerEntry entry;
  final TrackerEntryLinker linker;
  final Future<bool> Function(String url) open;

  @override
  State<OpenTrackerEntryDialog> createState() => _OpenTrackerEntryDialogState();
}

class _OpenTrackerEntryDialogState extends State<OpenTrackerEntryDialog> {
  /// The tracker whose page is being looked up.
  TrackerProviders? _finding;

  Future<void> _pick(TrackerProviders tracker) async {
    setState(() => _finding = tracker);
    final found = await widget.linker.find(widget.entry, tracker);
    // Closed meanwhile: the page is no longer wanted.
    if (!mounted) return;
    if (!found.exact) {
      botToast(
        context.l10n.open_entry_searching(trackInfos(tracker.syncId).$2),
      );
    }
    Navigator.pop(context);
    await widget.open(found.url);
  }

  @override
  Widget build(BuildContext context) => ShioriDialog(
    title: context.l10n.open_entry,
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final tracker in trackersWithPages(widget.entry.itemType))
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ShioriShape.card),
              ),
              leading: TrackerLogo(syncId: tracker.syncId),
              title: Text(trackInfos(tracker.syncId).$2),
              trailing: _finding == tracker
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
              enabled: _finding == null || _finding == tracker,
              onTap: _finding == null ? () => _pick(tracker) : null,
            ),
        ],
      ),
    ),
  );
}
