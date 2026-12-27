# Getting started

## Get a build

Builds are unfinished test builds. The newest ones are on the public
[test builds page](https://github.com/Wornox/Mangatan/releases/tag/preview),
with no GitHub account needed.

- **Windows:** use the small Mangatan Builds app, which lists the builds and
  starts the one you pick.
- **Android** (64-bit ARM): download a build marked **Android, updates your real
  app**. It replaces the installed Mangatan Sync, so back up first. Previews are
  apps of their own and leave it alone.

See [try a test build](try-a-test-build.md) for the steps.

**Windows for everyday use:** builds from the test builds page keep their own
library and never sync. For a build that uses your own library and syncs, sign
in to GitHub, open **Actions > Device builds**, pick the latest successful run
and download `Mangatan-windows-x64.zip` (not the one ending in `-preview`).
Extract it to a folder of its own and run `mangayomi.exe`.

Other platforms
the code supports (macOS, Linux, iOS) are not built or tested by this fork.

## Updating

- Install the new APK over the old one. Android refuses a build number lower
  than the installed one.
- On Windows, replace the program folder of your everyday build. Your data is
  stored elsewhere.
- **The new version window.** With **About > Check for app updates on startup**
  on, the app says when the upstream project has a newer release and shows its
  notes. It has no download button, so upstream's app cannot replace this one
  by accident: close it with **Later** and wait for this fork's build. **About
  > Check for update** opens the same window. There is nothing to set up.
  Test builds do not check on startup.

## Alongside Mangayomi

The Android app installs next to the original Mangayomi. The two may share
data folders: Android uses `Mangayomi` in shared storage, and Windows opens an
existing `Documents\Mangayomi` database when there is no `Documents\Mangatan`
one. Back up before trying both on one device.

## First run

The welcome screen lets you pick your libraries (Manga, Anime, Novels), add a
repository or a local folder, or restore a backup. You can open it again from
**Settings > General > Show the welcome screen**.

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

## A synced title says "Source is not installed!"

Sync copies your library, not your extensions. Press **Add source** on the
warning. The app finds the source in your repositories, installs it and
reopens the chapter. Add the repository first if it has none. **Migrate**
moves the title to a different source instead.
