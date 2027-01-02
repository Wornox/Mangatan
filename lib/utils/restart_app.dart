import 'dart:io';
import 'dart:ui' show AppExitType;

import 'package:flutter/services.dart' show ServicesBinding;
import 'package:mangayomi/services/preview_profile.dart';

/// Starts the app again and closes this one. Only for Windows and Linux.
Future<void> restartApp() async {
  await Process.start(Platform.resolvedExecutable, [
    restartedArgument,
  ], mode: ProcessStartMode.detached);
  // Stops the extension server on the way out, as closing the window does.
  await ServicesBinding.instance.exitApplication(AppExitType.cancelable);
}
