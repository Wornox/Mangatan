Mangatan Sync 1.0.1, **based on [Mangatan](https://github.com/1Selxo/Mangatan) 1.3.6**, for Windows and Android. This is a personal fork, not the official Mangatan.

## New since 1.0.0

- **Windows: the app closing by itself.** 1.0.0 was built with Flutter 3.50.0, which has a [known crash](https://github.com/flutter/flutter/issues/196618) when pictures load. 1.0.1 uses 3.50.4, which fixes it. This is the likely cause, not a proven one.
- **Choose folders** on the welcome screen: where the library (Windows), downloads, backups and the Mihon extension server are kept. A new library on Windows goes to `MangatanSync-data` in your user folder. A library you already have stays where it is.
- **Kavita and other Mihon extensions on a desktop:** the app now recognizes an extension server that belongs to another app, such as the original Mangayomi, and downloads the right one.
- **Raven Scans and other sites that moved** are followed to their new address after a Cloudflare check, also when you opened the page yourself.
- **"Did not open in time" should appear less often:** a page counts as open once it can be read.
- **The keyboard stays closed** when you look at a source's results.
- **About** also shows the Mangatan version the app is based on.

## Download

- **Android** (64-bit ARM): `Mangatan-Sync-1.0.1-android-arm64-v8a.apk`. Install it over the Mangatan Sync you have. Your library and settings stay.
- **Windows** (x64): `Mangatan-Sync-1.0.1-windows-x64.zip`. Extract it to its own folder and run `mangayomi.exe`. To update, close the app and replace the files in its folder.

Make a backup first (**More > Data and storage > Create backup**). Every step is in [getting started](https://github.com/Wornox/Mangatan/blob/v1.0.1/guides/getting-started.md). The build number is 277.

## Everything changed compared with Mangatan 1.3.6

### Sync between your devices ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.1/guides/sync.md))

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

### Finding titles ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.1/guides/searching-many-sources.md))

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
  button ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.1/guides/recommended-repositories.md)).

### Blocked sites and connections

- Cloudflare checks run in the background and many pass without a tap. Those
  that want a person are listed, and the page closes by itself afterwards
  ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.1/guides/blocked-sources.md)).
- The list of blocked sources says what the block is: a check, a refused
  connection, a missing page or a page that did not open.
- Sites that moved to another address, such as Raven Scans, are followed after
  their check, also when you opened the page yourself.
- A page counts as open once it can be read, not only when its advertisements
  have loaded.
- Requests are repeated when a site drops the connection without answering
  ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.1/guides/when-a-chapter-does-not-load.md)).
- Images load from sites that refuse requests without a Referer.
- The reader says when a site no longer has a chapter.

### Library and title pages ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.1/guides/library.md))

- **Current chapter** scrolls the list to where you are, and **Jump** to a
  chapter or episode number.
- Chapters and episodes are listed first to last, unless you picked a sort.
- The **Tracking** button is always there, greyed out until a tracker is set up.
- A library update no longer hangs on a source that does not answer. It names
  the title being checked, says at the end how many failed, and stops at once
  when you press **Stop**.

### Dictionary and translation ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.1/guides/tap-to-look-up.md))

- **Download Jitendex** installs a Japanese to English dictionary with one
  button.
- A tap on recognized text copies the whole speech bubble, and a finger tap
  always looks the word up.
- **Translate whole sentence** in the popup shows the English and every word
  with its reading, form and meanings.
- The popup says when no dictionary is installed or a word is not found, and
  scrolls with the mouse wheel on Windows.

### Video ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.1/guides/watching-anime-on-windows.md))

- The watch position is saved every 5 seconds, on pause and on closing, so a
  crash loses a few seconds at most.
- A resumed episode on Android no longer starts over.
- Windows decodes video in software by default, which avoids a crash in Intel's
  graphics driver. A crash when closing the window is fixed.

### Downloads ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.1/guides/downloads-and-local-files.md))

- One page that will not load no longer loses the chapter. The other pages are
  kept, expired addresses are renewed, and the message names the page and the
  reason.

### Windows and Android app

- **Choose folders** on the welcome screen sets where the library (Windows),
  downloads, backups and the Mihon extension server are kept
  ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.1/guides/folders.md)). A new library on Windows goes to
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

### Test builds ([guide](https://github.com/Wornox/Mangatan/blob/v1.0.1/guides/try-a-test-build.md))

- **Mangatan Builds**, a small app for Windows and one for Android, lists the
  test builds and starts or installs the one you pick.
- Test builds keep [their own library](https://github.com/Wornox/Mangatan/blob/v1.0.1/guides/preview-library.md) and never
  sync. On Windows, a button copies your library into them.

### Documentation

- [Guides](https://github.com/Wornox/Mangatan/blob/v1.0.1/guides/README.md) for every function and how to set it up.

## Good to know

- Update every device you sync, and the sync server if you run one.
- Downloads, extensions, dictionaries and tracker logins stay on each device.
- Some sites always want a person to pass their check, or block a VPN's address. The app does not get around that.
