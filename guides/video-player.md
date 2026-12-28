# Video player

Settings are under **Settings > Player**.

## Playback

Default speed, skip lengths, the point at which an episode counts as seen,
fullscreen, forced landscape, remembered volume and brightness. The next
episode starts after a countdown that **Stay on this episode** stops.

**AniSkip** skips intros. It needs the title tracked on MyAnimeList or
AniList.

Touch gestures: slide on the left for brightness, on the right for volume,
drag sideways to seek, double tap a side to skip, hold to speed up.

**TV player (beta)** is a player made for a TV remote.

## Stream options

Quality, audio and subtitle tracks, preferred resolution, bitrate limit,
automatic server switching after a stall, preparing the next episode,
picture in picture, frame stepping and stream diagnostics.

**Sub or Dub** is in the **Audio** tab, and under **Audio & server** on the
title page. See [audio language and server](audio-and-server.md).

## Subtitles

- Pick a track, load your own file or search online. Set delay, speed, font,
  position and colors.
- **Secondary subtitles** show a second language, optionally only on hover.
  Where the player supports it, they have a delay of their own: change it in
  steps of 50 ms, type a value, copy the primary delay or reset it.
- **Subtitle list** shows every line. Tap one to seek, or search it.
- **Jimaku** (Japanese subtitles): add your API key under **Settings > Player
  > Subtitles & Jimaku**. It can load matches automatically.
  Files saved as Shift JIS or UTF-16 are read as well.
- **REGEX** removes speaker names, bracketed text or music symbols. See
  [filtering subtitles](../docs/subtitle-regex.md).

Tap a word in a subtitle to look it up.

## Video OCR

For text burned into the picture, start video OCR and tap the recognized
text. See [OCR](ocr.md).

## Picture and decoder

- **Decoder:** hardware acceleration, decoder choice, debanding, pixel format.
- **GPU video output** is needed for mpv shaders such as Anime4K. On some
  Windows systems it can close the app after sleep or a driver update.
- **Video filters:** brightness, contrast, saturation, gamma, hue.
- **Audio:** preferred languages (also decide between Sub and Dub), pitch correction, channels, volume boost,
  delay.
- **Advanced:** mpv config files, mpv scripts and shaders, custom buttons
  that run Lua.

## Open video files with the app

**Settings > Player > Default video player.** See
[the steps per system](../docs/default-video-player.md).
