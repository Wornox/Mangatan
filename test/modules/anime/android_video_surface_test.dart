import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/anime/utils/android_video_surface.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
// ignore: implementation_imports
import 'package:media_kit_video/src/video_controller/android_video_controller/android_video_controller.dart';

/// Needs a real libmpv and a video of more than 20 seconds:
/// MANGATAN_LIBMPV=/path/libmpv.so.2 MANGATAN_VIDEO=/path/video.mp4
void main() {
  final libmpv = Platform.environment['MANGATAN_LIBMPV'];
  final video = Platform.environment['MANGATAN_VIDEO'];

  test(
    'a new Android surface keeps the playback position',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      MediaKit.ensureInitialized(libmpv: libmpv);
      const start = Duration(seconds: 15);
      const channel = MethodChannel('com.alexmercerind/media_kit_video');
      late final AndroidVideoController controller;
      var surface = 1;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            // As on Android: once the video's size is known, there is a new
            // surface. Only once, because outside Android media_kit reports the
            // size of the output, which changes with the surface.
            if (call.method == 'VideoOutputManager.SetSurfaceSize' &&
                surface == 1) {
              Future.microtask(() => controller.wid.value = ++surface);
            }
            return null;
          });

      final player = Player();
      controller = await AndroidVideoController.create(
        player,
        const VideoControllerConfiguration(vo: 'null', hwdec: 'no'),
      ) as AndroidVideoController;
      replaceSurfaceListener(controller);
      controller.wid.value = surface;
      await player.open(Media(video!, start: start));
      await Future<void>.delayed(const Duration(seconds: 2));
      expect(surface, 2);
      expect(player.state.position, greaterThanOrEqualTo(start));

      // The app goes to the background and comes back.
      controller.wid.value = 0;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      controller.wid.value = 3;
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(player.state.position, greaterThanOrEqualTo(start));
      await player.dispose();
    },
    skip: libmpv == null || video == null ? 'needs libmpv and a video' : false,
  );
}
