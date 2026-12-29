import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/modules/manga/reader/reader_eink_state.dart';
import 'package:mangayomi/modules/mining/widgets/reader_ocr_overlay.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:shiori/shiori.dart';

/// E-Ink mode: a plain white reader, for E-Ink displays.
class ReaderEInkSwitchRow extends StatelessWidget {
  const ReaderEInkSwitchRow({super.key});

  @override
  Widget build(BuildContext context) {
    unawaited(ReaderEInkState.initialize());
    return ValueListenableBuilder<bool>(
      valueListenable: ReaderEInkState.enabled,
      builder: (context, eInkMode, _) => ShioriSwitchRow(
        title: 'E-Ink mode',
        subtitle:
            'Uses a high-contrast white reader surface for E-Ink '
            'displays',
        value: eInkMode,
        onChanged: (value) => unawaited(ReaderEInkState.setEnabled(value)),
      ),
    );
  }
}

/// Mangatan's OCR: which engine reads the page, when it runs, and how its
/// boxes behave.
class ReaderOcrSettingsGroup extends StatelessWidget {
  const ReaderOcrSettingsGroup({super.key, this.mangaId});

  /// The open manga, whose own OCR trigger can be set here.
  final int? mangaId;

  @override
  Widget build(BuildContext context) {
    final mangaId = this.mangaId;
    unawaited(ReaderOcrState.initialize());
    return ShioriSettingsGroup(
      title: 'OCR',
      children: [
        ValueListenableBuilder<OcrEnginePreference>(
          valueListenable: ReaderOcrState.engine,
          builder: (context, engine, _) => ShioriValueRow<OcrEnginePreference>(
            title: 'OCR engine',
            value: engine,
            options: [
              for (final option in availableOcrEngines())
                ShioriChoice(option, ocrEngineLabel(option)),
            ],
            onChanged: (value) => unawaited(ReaderOcrState.setEngine(value)),
          ),
        ),
        if (mangaId != null) _MangaOcrTriggerRow(mangaId: mangaId),
        ValueListenableBuilder<int>(
          valueListenable: ReaderOcrState.parallelOcrLimit,
          builder: (context, limit, _) => ShioriValueRow<int>(
            title: 'Parallel OCR tasks',
            value: limit,
            options: const [
              ShioriChoice(1, '1', subtitle: 'Recommended'),
              ShioriChoice(2, '2', subtitle: 'Higher battery and network use'),
              ShioriChoice(3, '3', subtitle: 'Higher battery and network use'),
              ShioriChoice(4, '4', subtitle: 'Higher battery and network use'),
            ],
            onChanged: (value) =>
                unawaited(ReaderOcrState.setParallelOcrLimit(value)),
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: ReaderOcrState.outlineVisible,
          builder: (context, outlineVisible, _) => ShioriSwitchRow(
            title: 'Show OCR box outlines',
            value: outlineVisible,
            onChanged: (value) =>
                unawaited(ReaderOcrState.setOutlineVisible(value)),
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: ReaderOcrState.lookupOnHover,
          builder: (context, lookupOnHover, _) => ShioriSwitchRow(
            title: 'Lookup OCR text on hover',
            value: lookupOnHover,
            onChanged: (value) =>
                unawaited(ReaderOcrState.setLookupOnHover(value)),
          ),
        ),
      ],
    );
  }
}

/// When the pages of one manga are read: as the default in the OCR settings
/// says, or its own way.
class _MangaOcrTriggerRow extends StatelessWidget {
  const _MangaOcrTriggerRow({required this.mangaId});

  final int mangaId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      ReaderOcrState.scanTrigger,
      ReaderOcrState.mangaTriggers,
    ]),
    builder: (context, _) => ShioriValueRow<(OcrScanTrigger?,)>(
      title: 'OCR trigger for this manga',
      // In a record: a choice of null alone counts as none made.
      value: (ReaderOcrState.mangaTriggers.value[mangaId],),
      options: [
        ShioriChoice(
          (null,),
          'Default (${ocrScanTriggerLabel(ReaderOcrState.scanTrigger.value)})',
          subtitle: 'Follows OCR & panel navigation',
        ),
        for (final trigger in OcrScanTrigger.values)
          ShioriChoice(
            (trigger,),
            ocrScanTriggerLabel(trigger),
            subtitle: ocrScanTriggerDescription(trigger),
          ),
      ],
      onChanged: (value) =>
          unawaited(ReaderOcrState.setMangaTrigger(mangaId, value.$1)),
    ),
  );
}
