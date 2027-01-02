# Mangatan Sync

An app for reading manga and novels, watching anime and learning languages
through dictionary lookup and OCR, on Windows, Android and Linux.

**Mangatan Sync 1.0.3 is based on [Mangatan](https://github.com/1Selxo/Mangatan)
1.3.6**, which builds on [Mangayomi](https://github.com/kodjodevf/mangayomi).
It has everything Mangatan 1.3.6 has, plus the changes listed below.

This is a hobby project for personal use. It is not the official Mangatan, and
the upstream authors do not support it. Report problems with this fork here,
not upstream.

## Download

**[Newest version](https://github.com/Wornox/Mangatan/releases/latest)** for
Windows (x64) and Android (64-bit ARM). See
[how to install it](guides/getting-started.md#get-a-build). Releases after 1.0.3
are also for Linux (x64), made for [Omarchy](guides/omarchy.md). Other platforms
are not built or tested here. Unfinished work is on the
[test builds page](https://github.com/Wornox/Mangatan/releases/tag/preview).

## Guides

**[All guides are in the `guides/` folder](guides/README.md):** every
function and how to set it up. Start with
[getting started](guides/getting-started.md).

## Everything changed compared with Mangatan 1.3.6

### Sync between your devices ([guide](guides/sync.md))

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

### Finding titles ([guide](guides/searching-many-sources.md))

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
  button ([guide](guides/recommended-repositories.md)).

### Blocked sites and connections

- Cloudflare checks run in the background and many pass without a tap. Those
  that want a person are listed, and the page closes by itself afterwards
  ([guide](guides/blocked-sources.md)).
- The list of blocked sources says what the block is: a check, a refused
  connection, a missing page or a page that did not open.
- Sites that moved to another address, such as Raven Scans, are followed after
  their check, also when you opened the page yourself.
- A page counts as open once it can be read, not only when its advertisements
  have loaded.
- Requests are repeated when a site drops the connection without answering
  ([guide](guides/when-a-chapter-does-not-load.md)).
- Images load from sites that refuse requests without a Referer.
- The reader says when a site no longer has a chapter.

### Library and title pages ([guide](guides/library.md))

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

### Manga reader ([guide](guides/manga-reader.md))

- In webtoon and the continuous modes, the page at the middle of the screen is
  the current one, for the counter and for your saved progress. A chapter opens
  again at the same place on the page.
- The **OCR** button in the top bar and the one in the long press menu open one
  menu: read the current page, read the whole chapter, remove the text, or open
  the settings ([guide](guides/ocr.md#the-ocr-menu-in-the-reader)).
- **OCR trigger** has a default for every manga, and each manga can have its
  own.
- A message says when OCR cannot read a source because the dictionary profile
  is for another language.

### Dictionary and translation ([guide](guides/tap-to-look-up.md))

- **Download Jitendex** installs a Japanese to English dictionary with one
  button.
- A tap on recognized text copies the whole speech bubble, and a finger tap
  always looks the word up.
- **Translate whole sentence** in the popup shows the English and every word
  with its reading, form and meanings. It works on manga pages and on
  subtitles ([guide](guides/video-player.md#look-up-and-translate-subtitles)).
- You choose the subtitle languages in which the popup opens. English is off
  at first.
- The popup says when no dictionary is installed or a word is not found, and
  scrolls with the mouse wheel and touchpad on Windows.

### Video ([guide](guides/watching-anime-on-windows.md))

- The watch position is saved every 5 seconds, on pause and on closing, so a
  crash loses a few seconds at most.
- A resumed episode on Android no longer starts over.
- The **preferred languages** decide between Sub and Dub, for streaming and
  downloads. Each anime can have its own order for audio and subtitles, and its
  own server. A Dub can use the Sub's subtitles, and a failed stream no longer
  turns a Sub into a Dub ([guide](guides/audio-and-server.md)).
- **Sub / Dub** in the player's **Audio** tab switches while you watch, and the
  episode continues where it was.
- Japanese subtitles that Jimaku loads by itself are added to the menu, and the
  subtitle you chose stays ([guide](guides/video-player.md#subtitles)).
- Windows decodes video in software by default, which avoids a crash in Intel's
  graphics driver. A crash when closing the window is fixed.

### Downloads ([guide](guides/downloads-and-local-files.md))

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
  ([guide](guides/folders.md)). A new library on Windows goes to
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

### Test builds ([guide](guides/try-a-test-build.md))

- **Mangatan Builds**, a small app for Windows, one for Android and one for
  Linux ([Omarchy](guides/omarchy.md)), lists the test builds and starts or
  installs the one you pick.
- Test builds keep [their own library](guides/preview-library.md) and never
  sync. On Windows and Linux, a button copies your library into them.

### Documentation

- [Guides](guides/README.md) for every function and how to set it up.

## Branches

- `main`: the released version.
- `claude/wizardly-darwin-faf2xi`: new features being tested.
- `Mangatan`: an untouched copy of the original Mangatan.

## Building it yourself

You need the [Flutter SDK](https://docs.flutter.dev/get-started/install)
(3.50.4) and the [Rust toolchain](https://www.rust-lang.org/tools/install).

```bash
git submodule update --init --recursive
flutter pub get
flutter run
```

After changing the Rust API, regenerate the bindings with
`flutter_rust_bridge_codegen generate`.

## Technical notes

Design and protocol documents are in [`docs/`](docs/).

## License

    Copyright 2023 Moustapha Kodjo Amadou

    This program is free software: you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation, version 3 of the License.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
    GNU General Public License for more details.

## Disclaimer

The app does not host any content, and its developers are not affiliated with
any content provider.
