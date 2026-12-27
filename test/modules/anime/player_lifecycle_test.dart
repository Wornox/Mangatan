import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/anime/utils/player_lifecycle.dart';

void main() {
  group('Windows playback surface lifecycle', () {
    test('retires the texture for hidden and suspended states', () {
      expect(
        shouldSuspendWindowsPlaybackSurface(AppLifecycleState.hidden),
        isTrue,
      );
      expect(
        shouldSuspendWindowsPlaybackSurface(AppLifecycleState.paused),
        isTrue,
      );
      expect(
        shouldSuspendWindowsPlaybackSurface(AppLifecycleState.detached),
        isTrue,
      );
      expect(
        shouldSuspendWindowsPlaybackSurface(AppLifecycleState.inactive),
        isFalse,
      );
    });

    test('recreates the texture only after resume', () {
      expect(
        shouldResumeWindowsPlaybackSurface(AppLifecycleState.resumed),
        isTrue,
      );
      expect(
        shouldResumeWindowsPlaybackSurface(AppLifecycleState.hidden),
        isFalse,
      );
    });
  });

  test('episode replacement preserves desktop fullscreen', () {
    expect(
      shouldExitDesktopFullscreenOnDispose(
        isDesktop: true,
        isFullscreen: true,
        isEpisodeReplacement: true,
      ),
      isFalse,
    );
  });

  test('leaving the player exits desktop fullscreen', () {
    expect(
      shouldExitDesktopFullscreenOnDispose(
        isDesktop: true,
        isFullscreen: true,
        isEpisodeReplacement: false,
      ),
      isTrue,
    );
  });

  test('Windows avoids the crashing GPU texture output', () {
    expect(
      shouldUseHardwareAcceleratedVideoOutput(
        userEnabled: true,
        isWindows: true,
      ),
      isFalse,
    );
  });

  test('other platforms honor the GPU texture preference', () {
    expect(
      shouldUseHardwareAcceleratedVideoOutput(
        userEnabled: true,
        isWindows: false,
      ),
      isTrue,
    );
    expect(
      shouldUseHardwareAcceleratedVideoOutput(
        userEnabled: false,
        isWindows: false,
      ),
      isFalse,
    );
  });

  test('Windows uses the GPU texture only when opted in', () {
    expect(
      shouldUseHardwareAcceleratedVideoOutput(
        userEnabled: true,
        isWindows: true,
        windowsGpuOptIn: true,
      ),
      isTrue,
    );
    expect(
      shouldUseHardwareAcceleratedVideoOutput(
        userEnabled: false,
        isWindows: true,
        windowsGpuOptIn: true,
      ),
      isFalse,
    );
  });

  test('shaders need both the mpv config and the GPU output', () {
    expect(
      playerShadersAvailable(useMpvConfig: true, gpuVideoOutput: true),
      isTrue,
    );
    expect(
      playerShadersAvailable(useMpvConfig: true, gpuVideoOutput: false),
      isFalse,
    );
    expect(
      playerShadersAvailable(useMpvConfig: false, gpuVideoOutput: true),
      isFalse,
    );
  });

  test('desktop hides the shader presets its renderer cannot run', () {
    for (final isLinux in [true, false]) {
      expect(
        desktopShaderPresetSupported('set_anime_a', isLinux: isLinux),
        isTrue,
      );
      expect(desktopShaderPresetSupported('set_fsr', isLinux: isLinux), isTrue);
      expect(
        desktopShaderPresetSupported('set_luma', isLinux: isLinux),
        isFalse,
      );
      expect(
        desktopShaderPresetSupported('set_snapdragon', isLinux: isLinux),
        isFalse,
      );
    }
    expect(desktopShaderPresetSupported('set_nvidia', isLinux: true), isTrue);
    expect(desktopShaderPresetSupported('set_nvidia', isLinux: false), isFalse);
  });

  test('scaled output keeps the video shape and fits the screen', () {
    // A 720p video in a 1920x1080 window at 1x: scaled up to the window,
    // so an x2 upscaling shader sees a larger output than the source.
    expect(
      scaledVideoOutputSize(
        videoWidth: 1280,
        videoHeight: 720,
        logicalWidth: 1920,
        logicalHeight: 1080,
        devicePixelRatio: 1,
        cover: false,
      ),
      (width: 1920, height: 1080),
    );
    // A 4:3 video in a wide window: contained by height, covered by width.
    expect(
      scaledVideoOutputSize(
        videoWidth: 640,
        videoHeight: 480,
        logicalWidth: 1600,
        logicalHeight: 900,
        devicePixelRatio: 1,
        cover: false,
      ),
      (width: 1200, height: 900),
    );
    expect(
      scaledVideoOutputSize(
        videoWidth: 640,
        videoHeight: 480,
        logicalWidth: 1600,
        logicalHeight: 900,
        devicePixelRatio: 1,
        cover: true,
      ),
      (width: 1600, height: 1200),
    );
  });

  test('scaled output waits for the video size', () {
    expect(
      scaledVideoOutputSize(
        videoWidth: 0,
        videoHeight: 0,
        logicalWidth: 1920,
        logicalHeight: 1080,
        devicePixelRatio: 1,
        cover: false,
      ),
      isNull,
    );
  });

  test('Linux video output follows the physical viewport', () {
    expect(
      linuxVideoOutputSize(
        logicalWidth: 853,
        logicalHeight: 480,
        devicePixelRatio: 1.25,
      ),
      (width: 1068, height: 600),
    );
  });

  test(
    'Linux renders only the visible aspect and preserves shader scaling',
    () {
      ({int width, int height})? size(
        int w,
        int h, {
        bool software = false,
        bool cover = false,
        bool shaders = false,
      }) => linuxVideoOutputSize(
        logicalWidth: 1280,
        logicalHeight: 800,
        devicePixelRatio: 1,
        videoWidth: w,
        videoHeight: h,
        software: software,
        cover: cover,
        allowUpscale: shaders,
      );
      expect(size(3840, 2160), (width: 1280, height: 720));
      expect(size(640, 360), (width: 640, height: 360));
      expect(size(640, 360, shaders: true), (width: 1280, height: 720));
      expect(size(2160, 3840, software: true, cover: true), (
        width: 608,
        height: 1080,
      ));
      expect(size(1920, 1080, cover: true), (width: 1424, height: 800));
    },
  );

  test('Linux video output rejects an unbounded viewport', () {
    expect(
      linuxVideoOutputSize(
        logicalWidth: double.infinity,
        logicalHeight: 480,
        devicePixelRatio: 1,
      ),
      isNull,
    );
  });

  test('surface is hidden before waiting for the raster thread', () async {
    final events = <String>[];

    await retirePlaybackSurface(
      hideSurface: () => events.add('hidden'),
      waitForFrame: () async => events.add('frame'),
      rasterDrainDelay: Duration.zero,
    );

    expect(events, ['hidden', 'frame']);
  });

  test('player disposal waits for every listener cancellation', () async {
    final firstCancellation = Completer<void>();
    final secondCancellation = Completer<void>();
    var disposeCalls = 0;

    final cleanup = disposePlaybackSession(
      listenerCancellations: [
        firstCancellation.future,
        secondCancellation.future,
      ],
      disposePlayer: () async {
        disposeCalls++;
      },
    );

    firstCancellation.complete();
    await Future<void>.delayed(Duration.zero);
    expect(disposeCalls, 0);

    secondCancellation.complete();
    await cleanup;
    expect(disposeCalls, 1);
  });

  test('player is still disposed when listener cancellation fails', () async {
    var disposeCalls = 0;

    await expectLater(
      disposePlaybackSession(
        listenerCancellations: [
          Future<void>.error(StateError('cancel failed')),
        ],
        disposePlayer: () async {
          disposeCalls++;
        },
      ),
      throwsStateError,
    );

    expect(disposeCalls, 1);
  });

  test('player disposal waits for platform texture cleanup', () async {
    final textureCleanup = Completer<void>();
    var disposeCalls = 0;

    final cleanup = disposePlaybackSession(
      listenerCancellations: const [],
      beforeDisposePlayer: () => textureCleanup.future,
      disposePlayer: () async {
        disposeCalls++;
      },
    );

    await Future<void>.delayed(Duration.zero);
    expect(disposeCalls, 0);

    textureCleanup.complete();
    await cleanup;
    expect(disposeCalls, 1);
  });

  test(
    'player is still disposed when platform texture cleanup fails',
    () async {
      var disposeCalls = 0;

      await expectLater(
        disposePlaybackSession(
          listenerCancellations: const [],
          beforeDisposePlayer: () async => throw StateError('cleanup failed'),
          disposePlayer: () async {
            disposeCalls++;
          },
        ),
        throwsStateError,
      );

      expect(disposeCalls, 1);
    },
  );

  group('saving the position during playback', () {
    bool shouldSave(int position, {int? last, int from = 0, int opened = 60}) =>
        shouldSavePlaybackPosition(
          position: Duration(seconds: position),
          lastSaved: last == null ? null : Duration(seconds: last),
          resumeFrom: Duration(seconds: from),
          sinceOpened: Duration(seconds: opened),
        );

    test('saves a position that moved', () {
      expect(shouldSave(12), isTrue);
      expect(shouldSave(12, last: 7), isTrue);
      expect(shouldSave(12, last: 12), isFalse);
      expect(shouldSave(0), isFalse);
    });

    test('keeps the old position until playback has resumed from it', () {
      expect(shouldSave(1, from: 600, opened: 2), isFalse);
      expect(shouldSave(601, from: 600, opened: 2), isTrue);
      // The viewer went back, or the jump failed.
      expect(shouldSave(30, from: 600, opened: 30), isTrue);
    });
  });

  group('staying where the video was resumed', () {
    late ResumeGuard guard;
    bool lost(num position, {required int after}) => guard.lostAt(
      Duration(milliseconds: (position * 1000).round()),
      sinceOpened: Duration(seconds: after),
    );
    setUp(() => guard = ResumeGuard()..arm(const Duration(minutes: 10)));

    test('a jump back to the beginning is undone', () {
      expect(lost(0, after: 0), isFalse);
      expect(lost(600, after: 1), isFalse);
      expect(lost(0.04, after: 2), isTrue);
      // The seek back is on its way.
      expect(lost(0.08, after: 2), isFalse);
      expect(lost(600, after: 3), isFalse);
      expect(lost(0.04, after: 4), isTrue);
    });

    test('a video that never got there is sent there', () {
      expect(lost(1, after: 2), isFalse);
      expect(lost(5, after: 6), isTrue);
    });

    test('it gives up after three tries', () {
      for (var i = 0; i < 3; i++) {
        expect(lost(600, after: 1), isFalse);
        expect(lost(0.04, after: 2), isTrue);
      }
      expect(lost(600, after: 3), isFalse);
      expect(lost(0.04, after: 3), isFalse);
    });

    test('playback and the nearest frame are left alone', () {
      expect(lost(595, after: 1), isFalse);
      expect(lost(612, after: 12), isFalse);
    });

    test('jumps by the viewer are left alone', () {
      expect(lost(600, after: 1), isFalse);
      guard.disarm();
      expect(lost(0.04, after: 2), isFalse);
    });

    test('later jumps are left alone', () {
      expect(lost(620, after: 20), isFalse);
      expect(lost(0.04, after: 21), isFalse);
    });

    test('an episode opened at its beginning is not watched', () {
      guard.arm(Duration.zero);
      expect(guard.armed, isFalse);
      expect(lost(0.04, after: 6), isFalse);
    });
  });
}
