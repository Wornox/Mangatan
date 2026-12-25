import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/core/navigation/app_navigator.dart';
import 'package:mangayomi/eval/model/m_bridge.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/providers/browse_state_provider.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/services/fetch_item_sources.dart';
import 'package:mangayomi/utils/error_toast.dart';
import 'package:mangayomi/utils/headers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

final _adding = <int?>{};

/// Says that [manga]'s source is not installed, offering to add it from the
/// extension repositories or to move the title to another one.
void showSourceNotInstalled(
  BuildContext context,
  Manga manga, {
  VoidCallback? onAdded,
}) {
  // The toast outlives the widget that showed it.
  final container = ProviderScope.containerOf(context, listen: false);
  final l10n = l10nLocalizations(context)!;
  botToast(
    l10n.source_not_added,
    second: 6,
    tone: ShioriToastTone.warning,
    actions: [
      ShioriToastAction(l10n.add_source, () async {
        if (await addMissingSource(container, l10n, manga)) onAdded?.call();
      }),
      ShioriToastAction(
        l10n.migrate,
        () => AppNavigator.push('/migrate', extra: manga),
      ),
    ],
  );
}

/// Installs the source [manga] came from: by its id, else by its name and
/// language. Returns whether it is now installed; anything else is told to
/// the user.
Future<bool> addMissingSource(
  ProviderContainer container,
  AppLocalizations l10n,
  Manga manga,
) async {
  if (!_adding.add(manga.id)) return false;
  final name = manga.source ?? '';
  void Function()? dismiss;
  try {
    dismiss = botToast(l10n.source_adding(name), second: 120);
    var listing = await _listing(manga);
    if (listing == null) {
      if (container.read(extensionsRepoStateProvider(manga.itemType)).isEmpty) {
        botToast(l10n.source_needs_repo, tone: ShioriToastTone.warning);
        return false;
      }
      // The repositories may not have been read on this device yet.
      final refresh = fetchItemSourcesListProvider(
        reFresh: true,
        itemType: manga.itemType,
      );
      container.invalidate(refresh);
      await container.read(refresh.future);
      listing = await _listing(manga);
    }
    if (listing == null) {
      botToast(l10n.source_not_found(name), tone: ShioriToastTone.warning);
      return false;
    }
    if (!extensionInstallIsComplete(listing)) {
      final install = fetchItemSourcesListProvider(
        id: listing.id,
        reFresh: true,
        itemType: manga.itemType,
      );
      container.invalidate(install);
      await container.read(install.future);
    }
    await _pointAt(manga, listing.id!);
    // Its covers asked for headers while there were none to give.
    container.invalidate(headersProvider);
    botToast(l10n.source_added(listing.name ?? name));
    return true;
  } catch (error, stack) {
    dismiss?.call();
    toastError(error, stack: stack, source: 'add_missing_source');
    return false;
  } finally {
    _adding.remove(manga.id);
  }
}

/// The repository listing, or installed source, that [manga] belongs to.
Future<Source?> _listing(Manga manga) async {
  bool usable(Source source) =>
      source.itemType == manga.itemType &&
      (extensionInstallIsComplete(source) ||
          (source.sourceCodeUrl ?? '').isNotEmpty);

  final sourceId = manga.sourceId;
  if (sourceId != null) {
    final byId = await isar.sources.get(sourceId);
    if (byId != null && usable(byId)) return byId;
  }
  final named = await isar.sources
      .filter()
      .nameEqualTo(manga.source ?? '', caseSensitive: false)
      .findAll();
  final matches = named.where(usable).toList();
  final lang = manga.lang?.toLowerCase();
  // A title restored without its source carries a placeholder language: a
  // name only one source has is enough then, and never otherwise.
  return matches.where((s) => s.lang?.toLowerCase() == lang).firstOrNull ??
      (sourceId == null && matches.length == 1 ? matches.first : null);
}

/// A title with a source id is matched by that id alone. Kept to this device:
/// `updatedAt` stays, so the change is not synced over another device's id.
Future<void> _pointAt(Manga manga, int sourceId) async {
  if (manga.sourceId == null || manga.sourceId == sourceId) return;
  await isar.writeTxn(() async {
    final stored = await isar.mangas.get(manga.id!);
    if (stored == null) return;
    await isar.mangas.put(stored..sourceId = sourceId);
  });
  manga.sourceId = sourceId;
}
