import 'dart:io';

// ignore: depend_on_referenced_packages
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:mangayomi/services/preview_profile.dart';

/// In a test build for Linux, keeps its secrets apart from the installed app's.
///
/// The Linux plugin files all secrets in the user's keyring under an id that is
/// compiled in, and a test build is compiled as the same app.
void applyPreviewSecureStorage() {
  if (!Platform.isLinux || !hasPreviewProfile) return;
  final real = FlutterSecureStoragePlatform.instance;
  if (real is PreviewSecureStorage) return;
  FlutterSecureStoragePlatform.instance = PreviewSecureStorage(real);
}

/// Gives every key a prefix, and sees only the keys that have it.
class PreviewSecureStorage extends FlutterSecureStoragePlatform {
  PreviewSecureStorage(this._real);

  static const _prefix = 'preview.';

  final FlutterSecureStoragePlatform _real;

  @override
  Future<String?> read({
    required String key,
    required Map<String, String> options,
  }) => _real.read(key: '$_prefix$key', options: options);

  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) => _real.write(key: '$_prefix$key', value: value, options: options);

  @override
  Future<bool> containsKey({
    required String key,
    required Map<String, String> options,
  }) => _real.containsKey(key: '$_prefix$key', options: options);

  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) => _real.delete(key: '$_prefix$key', options: options);

  @override
  Future<Map<String, String>> readAll({
    required Map<String, String> options,
  }) async => {
    for (final MapEntry(:key, :value) in (await _real.readAll(
      options: options,
    )).entries)
      if (key.startsWith(_prefix)) key.substring(_prefix.length): value,
  };

  @override
  Future<void> deleteAll({required Map<String, String> options}) async {
    for (final key in (await readAll(options: options)).keys) {
      await delete(key: key, options: options);
    }
  }
}
