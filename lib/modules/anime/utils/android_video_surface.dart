import 'package:media_kit_video/media_kit_video.dart';
// The surface handling is not exported, and it is what has to change here.
// ignore: implementation_imports
import 'package:media_kit_video/src/video_controller/android_video_controller/android_video_controller.dart';

/// Keeps the playback position when Android hands the player another surface.
///
/// media_kit rewinds to the start on every surface change. One comes as soon as
/// the size of the video is known, about a second into a resumed episode, and
/// another when the app returns from the background. mpv redraws the current
/// frame by itself when its video output changes, so no seek is needed.
///
/// Call it right after creating [controller], so that it is in place before the
/// first video is opened. Does nothing on other platforms.
Future<void> keepPositionOnSurfaceChange(VideoController controller) async {
  final PlatformVideoController platform;
  try {
    platform = await controller.platform.future;
  } catch (_) {
    return; // Reported by the player: there is no video output at all.
  }
  if (platform is AndroidVideoController) replaceSurfaceListener(platform);
}

/// Swaps media_kit's surface listener for one that does not seek.
void replaceSurfaceListener(AndroidVideoController video) {
  void onSurface() => video.lock.synchronized(() => _useSurface(video));
  video.wid
    ..removeListener(video.widListener)
    ..addListener(onSurface);
}

/// The same steps as [AndroidVideoController.widListener], in the same order,
/// without its seek to zero at the end.
Future<void> _useSurface(AndroidVideoController video) async {
  if (video.platform.disposed) return;
  final wid = video.wid.value ?? 0;
  final width = video.rect.value?.width.toInt() ?? 1;
  final height = video.rect.value?.height.toInt() ?? 1;
  final vo = video.configuration.vo ?? 'gpu';
  // mpv crashes if it draws while the surface is being replaced.
  await video.setProperty('vo', 'null');
  await video.setProperties({
    'android-surface-size': '${width}x$height',
    'wid': '$wid',
    'vo': wid == 0 ? 'null' : vo,
    if (vo == 'mediacodec_embed') 'vid': wid == 0 ? 'no' : 'auto',
  });
}
