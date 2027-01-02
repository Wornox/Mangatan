# Getting started

## Get a build

**[Download the newest version](https://github.com/Wornox/Mangatan/releases/latest)**.
No GitHub account is needed.

**Android** (64-bit ARM, Android 7 or later)

1. On the phone, download the file ending in `android-arm64-v8a.apk` and open it.
2. Allow the browser to install apps if Android asks, then press **Install**.

**Windows** (10 or 11, x64)

1. Download the file ending in `windows-x64.zip` and extract it to a folder of
   its own.
2. Run `mangayomi.exe` in that folder. If Windows shows a warning because the
   app is not signed, choose **More info**, then **Run anyway**.

**Linux** (x64, such as Omarchy and Arch): releases after 1.0.3 have a file
ending in `linux-x64.tar.gz`. See [Linux and Omarchy](omarchy.md#install-the-real-app).

Other platforms the code supports (macOS, iOS) are not built or tested by this
fork.

To try unfinished work before it is released, see
[try a test build](try-a-test-build.md).

### Version numbers

This fork counts its own versions from 1.0.0. A release such as **1.0.3
(1.3.6)** is version 1.0.3 of this fork, based on Mangatan 1.3.6, so a lower
number than upstream's does not mean an older app. **About** shows both. The number after it in the name of a test build, such as 271,
counts every build and never goes down.

## Updating

Make a [backup](backup-and-data.md) first.

- **Android:** install the new APK over the old one. Your data stays. Android
  refuses a build number lower than the installed one.
- **Windows:** close the app and replace everything in its folder with the new
  files. Your data is stored elsewhere.
- **The new version window.** With **About > Check for app updates on startup**
  on, the app says when this fork has a newer version and shows its notes. It
  has no download button: get the version from the
  [releases page](https://github.com/Wornox/Mangatan/releases/latest). **About
  > Check for update** looks right away. New versions of the original Mangatan
  are not announced. There is nothing to set up.
  Test builds do not check on startup.

## Alongside Mangayomi

The Android app installs next to the original Mangayomi. The two may share
data folders: Android uses `Mangayomi` in shared storage, and Windows opens an
existing `Documents\Mangayomi` library when there is none in
`MangatanSync-data` or `Documents\Mangatan`. [Choose another
folder](folders.md) to keep them apart. Back up before trying both on one device.

## First run

The welcome screen lets you pick your libraries (Manga, Anime, Novels), add a
repository or a local folder, or restore a backup. **Choose folders** sets where
the app keeps its files: see [Choosing folders](folders.md). You can open the
screen again from **Settings > General > Show the welcome screen**.

## Add sources

The app comes with no content sources. Sources are extensions that you
install from a repository you choose.

1. Open **Settings > Browse**.
2. Open **Manage Manga Repo URLs** (or Anime, or Novel), press **+** and
   paste the repository's address. It ends in `.json` or `.pb`. Or press
   **+ Add recommended**: see
   [Recommended repositories](recommended-repositories.md).
3. Open **Browse > Extensions** and install what you want.
4. The source now shows under **Browse > Sources**. Pin the ones you use.

Useful switches in **Settings > Browse**: **Auto extension updates**, **NSFW
(+18) sources**, **Only include pinned sources** (global search) and
**Developer mode** (create and edit extension code).

You can also import a Mihon or Aniyomi extension APK from the Browse screen.
It runs code on your device, so import only APKs you trust.

## Extension server (Mihon extensions on desktop)

Mihon and Aniyomi extensions are Android code. On Android they run as they
are. On Windows and other desktops they need the proxy server bundle:

1. Open **Settings > Browse > Android Proxy Server (Mihon)**.
2. Press **Download** and wait for "Files installed".
3. The server starts with the app. **Start** and **Stop** are on the same
   screen.

The installed server starts straight away. A newer version is looked for and
downloaded in the background, and used the next time the app starts. To have it
at once, press **Update files** on the same screen.

The original Mangayomi has an extension server of its own, with the same file
name but a different way of talking to the app. If you copied a Mangayomi data
folder, that server can come along with it. Mangatan notices this the first
time it starts the server and downloads the right one (about 100 MB), so the
first extension you open can take a few minutes. The other file stays where it
is. If you chose a server or Java file in a folder of your own, nothing is
downloaded by itself: press **Update files**.

## A synced title says "Source is not installed!"

Sync copies your library, not your extensions. Press **Add source** on the
warning. The app finds the source in your repositories, installs it and
reopens the chapter. Add the repository first if it has none. **Migrate**
moves the title to a different source instead.
