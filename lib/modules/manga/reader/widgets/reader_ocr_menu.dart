import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:mangayomi/eval/model/m_bridge.dart' show botToast;
import 'package:mangayomi/modules/manga/reader/u_chap_data_preload.dart';
import 'package:mangayomi/modules/mining/widgets/reader_ocr_overlay.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

/// The reader's OCR menu, the same behind the button in the top bar and the
/// one in a page's long press menu.
///
/// [page] is the page pressed; without one, the page shown is meant.
/// [onSelected] runs before an item's own action, to close what the menu was
/// opened from. [context] is the reader's, which outlives that.
List<ShioriMenuItem> readerOcrMenuItems(
  BuildContext context, {
  UChapDataPreload? page,
  VoidCallback? onSelected,
}) {
  ShioriMenuItem item(
    String label,
    IconData icon,
    FutureOr<void> Function() action,
  ) => ShioriMenuItem(
    label: label,
    icon: icon,
    onSelected: () {
      onSelected?.call();
      action();
    },
  );

  return [
    item(
      'Current page OCR',
      Symbols.document_scanner_rounded,
      () => _scan(
        () => page == null
            ? ReaderOcrState.scanCurrentPageManually()
            : ReaderOcrState.scanPageManually(page),
      ),
    ),
    item(
      'Whole chapter OCR',
      Symbols.auto_stories_rounded,
      () => _scan(ReaderOcrState.scanWholeChapterManually),
    ),
    item('Remove OCR', Symbols.layers_clear_rounded, ReaderOcrState.removeOcr),
    item('Setting OCR', Symbols.settings_rounded, () {
      if (context.mounted) context.push('/ocrSettings');
    }),
  ];
}

/// Runs [scan], or says why it would find nothing.
Future<void> _scan(Future<void> Function() scan) async {
  final mismatch = await ReaderOcrState.languageMismatch();
  if (mismatch != null) {
    botToast(mismatch, second: 6);
    return;
  }
  await scan();
}
