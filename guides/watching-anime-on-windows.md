# Watch position and video decoding

## Your position is saved while you watch

The app saves where you are in an episode every 5 seconds, when you pause, when
you leave the player and when you close the window. This covers downloaded and
streamed episodes. If the app or the PC stops suddenly, the episode continues
at most a few seconds before that point.

There is nothing to set up. Two cases are not saved:

- Incognito mode is on.
- The episode is already marked as seen. Mark it as unseen first if you want
  to watch it again in parts.

An episode is marked as seen when you leave the player or the episode ends,
once you are past the point set in the player settings.

## Continuing an episode

**Resume**, or a tap on the episode, continues at the saved position. If the
video falls back to its beginning in the first 20 seconds, the player returns
to the saved position by itself, up to three times. Once you click, tap or
press a key in the player, it leaves every jump to you, so you can still go
back to the start.

When this happens, the app writes the reason to its log. To send it, open
**More > About > Share app logs** before you close the app.

## Video decoding on Windows

With **Hwdec** on **auto**, Windows decodes video in software, on the
processor. Before, it used the graphics chip through Direct3D 11, and a fault
in Intel's driver could close the app in the middle of an episode.

Software decoding uses more processor time and battery. If a video stutters,
4K for example, or if you want to save battery:

1. Open **More > Settings > Player > Decoder**.
2. Set **Hwdec** to **d3d11va-copy**.
3. Open the episode again.

If the app then closes during playback, set it back to **auto**. A newer
graphics driver from Intel may also help.
