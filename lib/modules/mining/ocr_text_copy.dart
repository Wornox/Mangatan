import 'package:flutter/services.dart';
import 'package:mangayomi/eval/model/m_bridge.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/core/navigation/app_navigator.dart';
import 'package:mangayomi/services/mining/ocr_block_reading.dart';
import 'package:mangayomi/services/mining/ocr_models.dart';

/// Copies [block]'s text, joined in reading order, and says so.
Future<void> copyOcrBlock(OcrTextBlock block) async {
  final text = orderedBlockSentence(block).trim();
  if (text.isEmpty) return;
  final context = navigatorKey.currentContext;
  final l10n = context == null ? null : l10nLocalizations(context);
  try {
    await Clipboard.setData(ClipboardData(text: text));
  } on PlatformException catch (error) {
    // Windows refuses while another program holds the clipboard open.
    botToast(
      l10n?.ocr_copy_failed('${error.message}') ?? 'Could not copy',
      second: 3,
    );
    return;
  }
  botToast(l10n?.ocr_copied ?? 'Copied', second: 1);
}
