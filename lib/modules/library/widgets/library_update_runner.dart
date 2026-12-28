import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/eval/model/m_bridge.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/modules/manga/download/providers/download_provider.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/services/library_updater.dart';
import 'package:mangayomi/services/update_errors_provider.dart';
import 'package:mangayomi/utils/extensions/build_context_extensions.dart';
import 'package:mangayomi/utils/log/logger.dart';
import 'package:shiori/shiori.dart';

Future<void> updateLibrary({
  required WidgetRef ref,
  required BuildContext context,
  required List<Manga> mangaList,
  required ItemType itemType,
  bool wholeLibrary = false,
}) async {
  final itemtype = itemType.name[0].toUpperCase() + itemType.name.substring(1);
  AppLogger.log("Starting $itemtype library update...");
  if (mangaList.isEmpty) {
    AppLogger.log("$itemtype library is empty. Nothing to update.");
    return;
  }
  // The run outlives this widget when the user opens another page, and a
  // disposed widget's ref throws.
  final container = ProviderScope.containerOf(context, listen: false);
  final updater = container.read(libraryUpdateProvider.notifier);
  // Don't start a second concurrent run.
  if (container.read(libraryUpdateProvider).running) return;

  void Function()? closeProgress;
  // Shown until the next step replaces it: one slow source must not make a
  // running update look finished.
  void showProgress(int done, int failed, int total, [Manga? checking]) {
    final closePrevious = closeProgress;
    closeProgress = !context.mounted
        ? null
        : botToast(
            [
              context.l10n.updating_library(done, failed, total),
              // Which title is being waited for, and from where.
              if (checking != null)
                [checking.name, checking.source].nonNulls.join(' • '),
            ].join('\n'),
            maxLines: 3,
            fontSize:
                13, // shiori: compact toast typography for library update HUD
            second: null,
            alignY: !context.isTablet ? 0.85 : 1,
            animationDuration: 0,
            dismissDirections: [DismissDirection.none],
            onlyOne: false,
          );
    closePrevious?.call();
  }

  updater.begin();
  final LibraryUpdateResult result;
  try {
    showProgress(0, 0, mangaList.length);
    result = await updater.runUpdate(
      mangaList: mangaList,
      itemtype: itemtype,
      wholeLibrary: wholeLibrary,
      onStart: (manga, done, failed, total) =>
          showProgress(done, failed, total, manga),
      onProgress: showProgress,
    );
  } catch (_) {
    closeProgress?.call();
    rethrow;
  } finally {
    updater.end();
  }
  final failures = result.failures;
  final failed = failures.length;
  if (result.queued > 0) {
    container.invalidate(processDownloadsProvider());
    container.read(processDownloadsProvider());
  }
  await Future.delayed(const Duration(seconds: 1));
  closeProgress?.call();
  if (context.mounted) {
    final l10n = context.l10n;
    botToast(
      (result.done < result.total
          ? l10n.library_update_stopped
          : l10n.library_update_finished)(result.done, result.total, failed),
      second: 5,
      alignY: !context.isTablet ? 0.85 : 1,
    );
  }
  // Persist this run's failures (empty list clears any previous ones) so they
  // can be reviewed and migrated away later from the Updates tab's error
  // screen, in addition to the dialog below.
  container.read(updateErrorsProvider.notifier).set(failures);
  if (context.mounted && failures.isNotEmpty) {
    // Show the failures in a dismissible dialog rather than a transient toast,
    // so the list can be reviewed at the user's pace and isn't missed when many
    // entries fail. See #623.
    await showDialog(
      context: context,
      builder: (context) => ShioriDialog(
        title: context.l10n.update_failed_count(failed),
        content: SizedBox(
          width: context.width(0.8),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: context.height(0.5)),
            // ListView.builder so rows are built lazily - a large library with
            // many failed updates won't build one widget per entry up front.
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: failures.length,
              itemBuilder: (context, index) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text("• ${failures[index].name}"),
              ),
            ),
          ),
        ),
        actions: [
          ShioriButton(
            label: context.l10n.ok,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}
