import 'dart:io';

import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:mangayomi/main.dart';

part 'player_decoder_state_provider.g.dart';

final hwdecs = {
  "no": ["all"],
  "auto": ["all"],
  "d3d11va": ["windows"],
  "d3d11va-copy": ["windows"],
  "videotoolbox": ["ios", "macos"],
  "videotoolbox-copy": ["ios", "macos"],
  "vaapi": ["linux"],
  "vaapi-copy": ["linux"],
  "vdpau": ["linux"],
  "vdpau-copy": ["linux"],
  "nvdec": ["all"],
  "nvdec-copy": ["all"],
  "mediacodec": ["android"],
  "mediacodec-copy": ["android"],
  "crystalhd": ["all"],
};

/// The decoder mpv is asked for when [mode] is chosen on [operatingSystem].
///
/// On Windows, automatic means software: mpv's own choice there is Direct3D 11
/// decoding, and Intel's driver can crash in it, which closes the app in the
/// middle of an episode. Choosing a hardware decoder by name still uses it.
String resolveHwdecMode(String mode, {required String operatingSystem}) {
  final support = hwdecs[mode] ?? const <String>[];
  final supported =
      support.contains("all") || support.contains(operatingSystem);
  if (operatingSystem == "windows" && (mode == "auto" || !supported)) {
    return "no";
  }
  if (supported) return mode;
  return operatingSystem == "android" ? "auto-safe" : "auto";
}

@riverpod
class HwdecModeState extends _$HwdecModeState {
  @override
  String build({bool rawValue = false}) {
    final hwdecMode = settingsRepository.current.hwdecMode ?? "auto";
    if (rawValue) {
      return hwdecMode;
    }
    return resolveHwdecMode(
      hwdecMode,
      operatingSystem: Platform.operatingSystem,
    );
  }

  void set(String value) {
    state = value;
    settingsRepository.update((s) => s.hwdecMode = value);
  }
}

@riverpod
class EnableHardwareAccelState extends _$EnableHardwareAccelState {
  @override
  bool build() {
    return isar.settings.getSync(227)!.enableHardwareAcceleration ??
        (Platform.isMacOS ? false : true);
  }

  void set(bool value) {
    state = value;
    settingsRepository.update((s) => s.enableHardwareAcceleration = value);
  }
}

@riverpod
class DebandingState extends _$DebandingState {
  @override
  DebandingType build() {
    return settingsRepository.current.debandingType;
  }

  void set(DebandingType value) {
    state = value;
    settingsRepository.update((s) => s.debandingType = value);
  }
}

@riverpod
class UseGpuNextState extends _$UseGpuNextState {
  @override
  bool build() {
    return settingsRepository.current.enableGpuNext ?? false;
  }

  void set(bool value) {
    state = value;
    settingsRepository.update((s) => s.enableGpuNext = value);
  }
}

@riverpod
class UseYUV420PState extends _$UseYUV420PState {
  @override
  bool build() {
    return settingsRepository.current.useYUV420P ?? false;
  }

  void set(bool value) {
    state = value;
    settingsRepository.update((s) => s.useYUV420P = value);
  }
}
