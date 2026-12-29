# Audio language and server of an anime

Most anime sources offer an episode as several streams. Each stream has one
version and comes from one server (also called a mirror):

- **Sub:** the original audio, usually Japanese, with subtitles.
- **Dub:** dubbed audio, usually English.

The **Quality** tab in the player lists them all, for example
`1080p - ZokoAnime [Sub]`. The audio language is therefore chosen by choosing
a stream.

## The language order

**Settings > Player > Audio > Preferred languages** holds the order for all
titles, as codes: `ja, en` means Japanese first, then English. It chooses:

- **Sub or Dub.** Japanese (also Chinese and Korean) means the Sub. English
  means the Dub, unless the source names another language for it.
- **The audio track** inside a video that has several, such as your own file.

Left empty, the first stream the source lists plays. Some extensions have their
own settings for that order: open the title's menu > **Extension settings**.

For subtitles, the **Default subtitle language** (Settings > Player) comes
first, then the other preferred languages.

If you want Japanese audio, put `ja` before `en`. `en, ja` plays the Dub
wherever there is one.

## Set it for one anime

On the anime's page, press **Audio & server**:

- **Audio** and **Subtitles** open a list of your languages. Drag one by its
  handle, or tap it to move it to the top. This changes only this title.
- **Follow Settings again** drops the title's own order.
- **Settings**, always last, opens the page where the default is set.
- **Server:** Auto or one of the known servers. The list fills as you watch.
  **Load servers** asks the source right away. If the chosen server does not
  have an episode, another one is used.

The first language that an episode has is used. The choice is kept on this
device and is not synced. It applies the next time an episode is opened.

The app can only offer the servers that the extension returns. The website may
show more.

## Change it while watching

Open the player settings, tab **Audio**, and press **Sub** or **Dub**. The
episode continues where you are, and that language moves to the top of the
title's order. The buttons appear only when the source names the versions.
Picking a stream in the **Quality** tab does the same.

Subtitles picked in the player, or **None**, are remembered for the title until
you change its subtitle order.

## English audio with English subtitles

A Dub usually has no subtitles, or only those of its signs and songs. When a
Dub plays, the app takes the subtitles from the Sub of the same episode, shown
as **English (from Sub)**. This happens only when:

- the source gives the Sub's subtitles as a separate file, not drawn into the
  picture, and
- both versions are equally long, within two seconds, so the lines come at the
  right time. The length can be checked only for HLS (`.m3u8`) streams.

Otherwise the Sub's subtitles stay in the player's subtitle list, and you can
try them yourself. Pick **None** if you want no subtitles. They follow what the
Japanese says, so the words differ from the English voices.

## Downloads

A download uses the same order as streaming. If the first language is not on
offer, the next one is saved and a message says so. The file holds only the
version it was saved with, so the player cannot switch it. To change it, change
the order, delete the download and download it again, or stream the episode.

Some streams send the picture and the sound apart. The sound is then saved in
a folder next to the video, `Episode 1_audio`, and plays with it. When there
are several languages, those in your order are saved, and you can switch
between them in the player's **Audio** tab.

A downloaded Dub also gets the Sub's subtitles, under the same conditions.

Deleting a downloaded episode deletes everything saved with it: the video, its
separate sound, its subtitles, also ones you added, and parts of an unfinished
download. Cancelling an episode's download does the same with what was saved so
far. If old files of an episode are still there when you download it, they are
deleted first, so a download always starts fresh.

A file that is playing cannot be deleted on Windows. The app then says that
some files are in use: close the episode, download it again and delete it.
Deleted and cancelled downloads are listed in the log (**Share logs**).

If a stream fails, the download tries the other streams of the same version. It
never saves a Dub because a Sub broke.

## When a stream fails

**Switch servers on failure or a 20s stall** (player settings, **Playback**)
tries the other streams of the same version. When none works, the error is
shown, and you can pick the other version yourself.
