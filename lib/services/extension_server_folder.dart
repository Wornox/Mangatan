import 'dart:async';

import 'package:mangayomi/modules/more/settings/browse/extension_server/extension_server_utils.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:mangayomi/services/app_folders.dart';
import 'package:mangayomi/services/m_extension_server.dart';

/// Keeps the Mihon extension server in [folder] from now on, or in the default
/// folder when it is null.
///
/// Uses the server that is there, or else has the usual setup download one.
/// The files in the folder used until now stay: another app may use them.
Future<void> useExtensionServerFolder(
  MExtensionServerPlatform server,
  String? folder,
) async {
  (await AppFolders.load()).setExtensionServer(folder);
  // Also ends a download into the old folder.
  await server.stopServer();
  final settings = settingsRepository.current;
  final found = await findExistingExtensionServer(
    await StorageProvider().getExtensionServerDirectory(),
    java: settings.jrePath ?? '',
    jar: settings.extensionServerPath ?? '',
  );
  settingsRepository.update(
    (s) => s
      ..jrePath = found?.jrePath ?? ''
      ..extensionServerPath = found?.jarPath ?? '',
  );
  unawaited(server.startServer());
}
