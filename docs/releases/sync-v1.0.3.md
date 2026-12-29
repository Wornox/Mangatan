Mangatan Sync 1.0.3, **based on [Mangatan](https://github.com/1Selxo/Mangatan) 1.3.6**, for Windows and Android. This is a personal fork, not the official Mangatan.

## New since 1.0.2

### One OCR menu in the manga reader ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/ocr.md#the-ocr-menu-in-the-reader))

OCR finds the text on a page, so you can tap it to look words up. The **OCR** button in the reader's top bar and **OCR** in the long press menu now open the same menu:

- **Current page OCR** reads one page: the one shown, or the one you pressed.
- **Whole chapter OCR** reads every page of the open chapter, starting from the page shown.
- **Remove OCR** takes the recognized text off the open manga and stops reading it, until you pick one of the two above or restart the app. Other manga keep theirs.
- **Setting OCR** opens the OCR settings.

If nothing can be read because the source and the dictionary profile are in different languages, a message now says so.

**Changed:** with the automatic trigger, the button in the top bar used to hide and show the text in every manga. For that, tap the page with two fingers, or use **Settings > OCR & panel navigation > Show OCR in reader**.

### OCR trigger: a default, and one for each manga ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/ocr.md#another-trigger-for-one-manga))

- **Settings > OCR & panel navigation > OCR trigger** is the default for every manga. **Automatic** reads pages in the background, **Manual** reads only what you pick in the OCR menu. It was called **Recognition trigger**, and Manual was **On tap**. Your choice is kept.
- **OCR trigger for this manga**, in the reader's settings, sets another one for the open manga only. **Default** follows the setting above again. Before, changing it in the reader changed it for every manga.

The choice for a manga stays on the device and is not synced.

### Reading progress follows the middle of the screen ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/manga-reader.md#which-page-counts-as-the-current-one))

This is about the webtoon, vertical continuous and horizontal continuous modes, where several pages can be on screen at once.

- The page at the **middle of the screen** is the current one. The counter goes from page 1 to page 2 when the top of page 2 reaches the middle, at any window size and while zoomed in. This page is also saved as your progress.
- The start of a chapter always counts as its first page and the end as its last, even when that page is too short to reach the middle.
- Opening a chapter again returns to the same place on the page.
- When several short pages fit on the screen, next and previous go to the page after or before those, so the screen always moves and nothing is skipped.

### Reset progress for manga ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/library.md#title-page))

- Hold or right-click a chapter, select more if you like, and press the circular arrow in the bar at the bottom. The chapters look like you never started them: no read mark and no saved page. Until now this was only there for anime episodes.
- **Resume** goes back to the nearest earlier chapter you have read. With no progress left, the manga leaves History and the **Continue** row.
- Downloads, bookmarks and trackers stay. This cannot be undone, and device sync carries it to your other devices.

## Download

- **Android** (64-bit ARM): `Mangatan-Sync-1.0.3-android-arm64-v8a.apk`. Install it over the Mangatan Sync you have. Your library and settings stay.
- **Windows** (x64): `Mangatan-Sync-1.0.3-windows-x64.zip`. Extract it to its own folder and run `mangayomi.exe`. To update, close the app and replace the files in its folder.

Make a backup first (**More > Data and storage > Create backup**). Every step is in [getting started](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/getting-started.md). The build number is 302.

## Everything changed compared with Mangatan 1.3.6

### Sync between your devices ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/sync.md))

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

### Finding titles ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/searching-many-sources.md))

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
  button ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/recommended-repositories.md)).

### Blocked sites and connections

- Cloudflare checks run in the background and many pass without a tap. Those
  that want a person are listed, and the page closes by itself afterwards
  ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/blocked-sources.md)).
- The list of blocked sources says what the block is: a check, a refused
  connection, a missing page or a page that did not open.
- Sites that moved to another address, such as Raven Scans, are followed after
  their check, also when you opened the page yourself.
- A page counts as open once it can be read, not only when its advertisements
  have loaded.
- Requests are repeated when a site drops the connection without answering
  ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/when-a-chapter-does-not-load.md)).
- Images load from sites that refuse requests without a Referer.
- The reader says when a site no longer has a chapter.

### Library and title pages ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/library.md))

- **Current chapter** scrolls the list to where you are, and **Jump** to a
  chapter or episode number.
- Chapters and episodes are listed first to last, unless you picked a sort.
- The **Tracking** button is always there, greyed out until a tracker is set up.
- The blue bar in the **Continue** row shows how far you are in that chapter or
  episode, not how much of the series is finished.
- **Reset progress** makes the selected chapters or episodes look like you
  never started them.
- **Recommendations**, **Watch order** and **Sequels** open from the title page.
- A library update no longer hangs on a source that does not answer. It names
  the title being checked, says at the end how many failed, and stops at once
  when you press **Stop**.

### Manga reader ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/manga-reader.md))

- In webtoon and the continuous modes, the page at the middle of the screen is
  the current one, for the counter and for your saved progress. A chapter opens
  again at the same place on the page.
- The **OCR** button in the top bar and the one in the long press menu open one
  menu: read the current page, read the whole chapter, remove the text, or open
  the settings ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/ocr.md#the-ocr-menu-in-the-reader)).
- **OCR trigger** has a default for every manga, and each manga can have its
  own.
- A message says when OCR cannot read a source because the dictionary profile
  is for another language.

### Dictionary and translation ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/tap-to-look-up.md))

- **Download Jitendex** installs a Japanese to English dictionary with one
  button.
- A tap on recognized text copies the whole speech bubble, and a finger tap
  always looks the word up.
- **Translate whole sentence** in the popup shows the English and every word
  with its reading, form and meanings. It works on manga pages and on
  subtitles ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/video-player.md#look-up-and-translate-subtitles)).
- You choose the subtitle languages in which the popup opens. English is off
  at first.
- The popup says when no dictionary is installed or a word is not found, and
  scrolls with the mouse wheel and touchpad on Windows.

### Video ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/watching-anime-on-windows.md))

- The watch position is saved every 5 seconds, on pause and on closing, so a
  crash loses a few seconds at most.
- A resumed episode on Android no longer starts over.
- The **preferred languages** decide between Sub and Dub, for streaming and
  downloads. Each anime can have its own order for audio and subtitles, and its
  own server. A Dub can use the Sub's subtitles, and a failed stream no longer
  turns a Sub into a Dub ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/audio-and-server.md)).
- **Sub / Dub** in the player's **Audio** tab switches while you watch, and the
  episode continues where it was.
- Japanese subtitles that Jimaku loads by itself are added to the menu, and the
  subtitle you chose stays ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/video-player.md#subtitles)).
- Windows decodes video in software by default, which avoids a crash in Intel's
  graphics driver. A crash when closing the window is fixed.

### Downloads ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/downloads-and-local-files.md))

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
  ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/folders.md)). A new library on Windows goes to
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

### Test builds ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/try-a-test-build.md))

- **Mangatan Builds**, a small app for Windows and one for Android, lists the
  test builds and starts or installs the one you pick.
- Test builds keep [their own library](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/preview-library.md) and never
  sync. On Windows, a button copies your library into them.

### Documentation

- [Guides](https://github.com/Wornox/Mangatan/blob/v1.0.3/guides/README.md) for every function and how to set it up.

## Good to know

- Update every device you sync, and the sync server if you run one.
- Downloads, extensions, dictionaries and tracker logins stay on each device.
- Some sites always want a person to pass their check, or block a VPN's address. The app does not get around that.
