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
  > Subtitles & Jimaku**. It can load matches automatically: they are added to
  the subtitle menu, a popup says "Japanese subtitles available", and the
  subtitle you had stays. Pick them in the menu to read them. **Search Jimaku**
  in that menu switches to what it finds.
  Files saved as Shift JIS or UTF-16 are read as well.
- **REGEX** removes speaker names, bracketed text or music symbols. See
  [filtering subtitles](../docs/subtitle-regex.md).

### Look up and translate subtitles

Needs a dictionary, see [dictionary and translation](dictionary-and-translation.md#set-up).

1. Point the mouse at a word in a Japanese subtitle, or tap it on a phone. The
   popup shows its meanings, and with a mouse the video pauses meanwhile.
2. Press **Translate whole sentence** at the bottom of the popup. It shows the
   whole line, its English translation and every word in order.
3. Press **Back to the word** to return. Turn the mouse wheel over the popup to
   scroll it. Move the mouse away and the video goes on.

The translation comes from Google Translate, so pressing the button sends that
line to Google and needs the internet. More about it in
[tap to look up](tap-to-look-up.md#translate-the-whole-sentence).

**Choose the languages:** open **Settings > Player > Subtitles & Jimaku** and
look for **Dictionary popup on subtitles**. A subtitle in a language that is
off opens no popup and does not pause the video. Everything is on except
**English**. Switch English on if you read English with an English dictionary;
the translation goes into English, so English lines have no translate button.

The app looks at the writing itself: a line with Japanese letters counts as
Japanese, whatever the source calls the track.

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
