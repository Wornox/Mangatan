Mangatan Sync 1.0.2, **based on [Mangatan](https://github.com/1Selxo/Mangatan) 1.3.6**, for Windows and Android. This is a personal fork, not the official Mangatan.

## New since 1.0.1

### Choose the language and server of an anime ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/audio-and-server.md))

- **Settings > Player > Audio > Preferred languages** now also decides between Sub and Dub. `ja, en` plays the Sub first, `en, ja` the Dub. Left empty, the source's own order counts, as before.
- **Audio & server** is a new button on an anime's page. It gives that anime its own order for audio and for subtitles, and its own server. Drag a language up, or tap it. **Settings** at the bottom opens the default for all titles.
- **Sub / Dub** is a new switch in the player's **Audio** tab. The episode continues where it was, and the choice is kept for that anime.
- **English audio with English subtitles:** a Dub without full subtitles takes them from the Sub of the same episode, when the source has them as a separate file and both versions are equally long.
- When a stream fails, only streams of the same version are tried. A Sub no longer turns into a Dub.
- A sound device that cannot be opened no longer makes the player change servers.

These choices are kept on each device and are not synced.

### Episode downloads ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/downloads-and-local-files.md))

- **Downloads without sound are fixed.** Some sources send the sound apart from the picture, and only the picture was saved. The sound is now saved too, in each of your languages the stream has, and you can switch between them offline.
- Downloads follow the language order and server set under **Audio & server**.
- **Cancelling stops the download at once.** Before, the rest of the episode could still be downloaded.
- **Deleting or cancelling an episode removes everything it saved:** video, sound, subtitles, unfinished parts and the empty folders. A new download starts fresh.
- When Windows still has a file in use, the app keeps trying for a few minutes, then says so. **Share logs** lists deleted and cancelled downloads.

An episode that 1.0.1 saved without sound stays silent. Delete it and download it again.

### Subtitles and dictionary ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/video-player.md#look-up-and-translate-subtitles))

- **Translate whole sentence** works on subtitles too. It shows the line, its English translation and every word with its reading and meaning.
- **Dictionary popup on subtitles**, a new setting under **Settings > Player > Subtitles & Jimaku**, picks the subtitle languages the popup opens on. **English is off at first**, so English subtitles no longer open a popup or pause the video. Switch it on there if you want it.
- **Jimaku no longer replaces your subtitle.** Japanese subtitles it finds by itself are added to the subtitle menu, and a message says they are available. **Search Jimaku** still switches to what it finds.
- The mouse wheel and the touchpad scroll the dictionary popup on Windows, in videos and manga.

### Library and title pages ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/library.md))

- **The blue bar in the Continue row** shows how far you are in the chapter or episode named under the cover. Before, it showed how much of the series was finished. If a started episode has no bar, open it once.
- **Reset progress:** hold or right-click an episode and press the circular arrow. The episode looks like you never started it. Downloads, bookmarks and trackers stay. This cannot be undone, and device sync carries it to your other devices.
- **Recommendations, Watch order and Sequels** open again from an anime's page. **Sequels** needs the anime to be linked to MyAnimeList or AniList. It now also shows when another tracker was linked first.

## Download

- **Android** (64-bit ARM): `Mangatan-Sync-1.0.2-android-arm64-v8a.apk`. Install it over the Mangatan Sync you have. Your library and settings stay.
- **Windows** (x64): `Mangatan-Sync-1.0.2-windows-x64.zip`. Extract it to its own folder and run `mangayomi.exe`. To update, close the app and replace the files in its folder.

Make a backup first (**More > Data and storage > Create backup**). Every step is in [getting started](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/getting-started.md). The build number is 296.

## Everything changed compared with Mangatan 1.3.6

### Sync between your devices ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/sync.md))

- Pair devices with a QR code or a link. Native sync then runs over an
  encrypted connection, without an account or password.
- A **Sync** button in the navigation, which says why when it cannot sync.
- Sync starts by itself after a finished chapter or episode and after adding or
  removing a title. Auto sync can run every minute.
- A change made while a sync is running is no longer left out.
- Copies of one title from different sources, or two languages of one source,
  stay separate. Removing one no longer removes the other.
- **Add source** on a synced title whose extension is missing installs it from
  your repositories and reopens the chapter.

### Finding titles ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/searching-many-sources.md))

- **Search** is the first tab of Browse, next to Sources and Extensions, and
  keeps its results while you look at the other tabs.
- All sources are searched at the same time, so a slow one holds up nothing.
- Only titles that match your words are shown. Small typing mistakes are fine.
- The Populars of each source are saved and show at once. **Refresh** loads new
  ones.
- Each source is searched with its own default filters, which fixes sources
  that failed or returned unrelated titles.
- Sources that failed are listed apart from those that found nothing, with the
  reason in plain words.
- The keyboard stays closed when you look at a source's results.
- **Add recommended** adds the known working extension repositories with one
  button ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/recommended-repositories.md)).

### Blocked sites and connections

- Cloudflare checks run in the background and many pass without a tap. Those
  that want a person are listed, and the page closes by itself afterwards
  ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/blocked-sources.md)).
- The list of blocked sources says what the block is: a check, a refused
  connection, a missing page or a page that did not open.
- Sites that moved to another address, such as Raven Scans, are followed after
  their check, also when you opened the page yourself.
- A page counts as open once it can be read, not only when its advertisements
  have loaded.
- Requests are repeated when a site drops the connection without answering
  ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/when-a-chapter-does-not-load.md)).
- Images load from sites that refuse requests without a Referer.
- The reader says when a site no longer has a chapter.

### Library and title pages ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/library.md))

- **Current chapter** scrolls the list to where you are, and **Jump** to a
  chapter or episode number.
- Chapters and episodes are listed first to last, unless you picked a sort.
- The **Tracking** button is always there, greyed out until a tracker is set up.
- The blue bar in the **Continue** row shows how far you are in that chapter or
  episode, not how much of the series is finished.
- **Reset progress** makes the selected episodes look like you never started
  them.
- **Recommendations**, **Watch order** and **Sequels** open from the title page.
- A library update no longer hangs on a source that does not answer. It names
  the title being checked, says at the end how many failed, and stops at once
  when you press **Stop**.

### Dictionary and translation ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/tap-to-look-up.md))

- **Download Jitendex** installs a Japanese to English dictionary with one
  button.
- A tap on recognized text copies the whole speech bubble, and a finger tap
  always looks the word up.
- **Translate whole sentence** in the popup shows the English and every word
  with its reading, form and meanings. It works on manga pages and on
  subtitles ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/video-player.md#look-up-and-translate-subtitles)).
- You choose the subtitle languages in which the popup opens. English is off
  at first.
- The popup says when no dictionary is installed or a word is not found, and
  scrolls with the mouse wheel and touchpad on Windows.

### Video ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/watching-anime-on-windows.md))

- The watch position is saved every 5 seconds, on pause and on closing, so a
  crash loses a few seconds at most.
- A resumed episode on Android no longer starts over.
- The **preferred languages** decide between Sub and Dub, for streaming and
  downloads. Each anime can have its own order for audio and subtitles, and its
  own server. A Dub can use the Sub's subtitles, and a failed stream no longer
  turns a Sub into a Dub ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/audio-and-server.md)).
- **Sub / Dub** in the player's **Audio** tab switches while you watch, and the
  episode continues where it was.
- Japanese subtitles that Jimaku loads by itself are added to the menu, and the
  subtitle you chose stays ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/video-player.md#subtitles)).
- Windows decodes video in software by default, which avoids a crash in Intel's
  graphics driver. A crash when closing the window is fixed.

### Downloads ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/downloads-and-local-files.md))

- Episodes whose source sends the sound apart from the picture are saved with
  their sound, in several languages when the source has them.
- Deleting an episode, or cancelling its download, removes all its files, so
  the next download starts fresh. A cancelled download stops at once.
- One page that will not load no longer loses the chapter. The other pages are
  kept, expired addresses are renewed, and the message names the page and the
  reason.

### Windows and Android app

- **Choose folders** on the welcome screen sets where the library (Windows),
  downloads, backups and the Mihon extension server are kept
  ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/folders.md)). A new library on Windows goes to
  `MangatanSync-data` in your user folder, apart from other Mangayomi apps.
- Extensions built with Kotlin 2.4, such as Kavita 1.6.31, work on Windows.
- An extension server that belongs to another app, such as the original
  Mangayomi, is recognized and replaced by the right one.
- Built with Flutter 3.50.4, which fixes a known crash on Windows when pictures
  load.
- Desktop windows as narrow as a phone get the phone layout.
- The Windows download runs without installing the Visual C++ runtime first.
- **Share logs** saves a text file on Windows, where the share window failed.
- The Android app has its own ID, so it installs next to Mangayomi.
- The app is called Mangatan Sync, has its own version numbers and looks for
  new versions of this fork, not of upstream. **About** also shows the Mangatan
  version it is based on.

### Test builds ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/try-a-test-build.md))

- **Mangatan Builds**, a small app for Windows and one for Android, lists the
  test builds and starts or installs the one you pick.
- Test builds keep [their own library](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/preview-library.md) and never
  sync. On Windows, a button copies your library into them.

### Documentation

- [Guides](https://github.com/Wornox/Mangatan/blob/v1.0.2/guides/README.md) for every function and how to set it up.

## Good to know

- Update every device you sync, and the sync server if you run one.
- Downloads, extensions, dictionaries and tracker logins stay on each device.
- Some sites always want a person to pass their check, or block a VPN's address. The app does not get around that.
