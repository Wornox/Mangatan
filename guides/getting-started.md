# Getting started

## Get a build

This fork publishes no releases. Builds are made by GitHub Actions, and you
need to be signed in to GitHub to download them.

1. Open the repository's **Actions** tab and pick **Device builds**.
2. Open the latest successful run.
3. Under **Artifacts**, download:
   - `Mangatan-windows-x64`: a zip for Windows. Extract it to a folder of its
     own and run `mangayomi.exe`.
   - `Mangatan-android-arm64-stable-key`: the APK for 64-bit ARM phones.

A build whose Android artifact ends in `temporary-key` cannot update an
installed app.

> **Not merged yet ([#1](https://github.com/Wornox/Mangatan/pull/1)):** every
> pull request also gets its own preview APK and Windows zip, linked from the
> run summary.

Other platforms the code supports (macOS, Linux, iOS) are not built or tested
by this fork.

## Updating

- Install the new APK over the old one. Android refuses a build number lower
  than the installed one.
- On Windows, replace the program folder. Your data is stored elsewhere.
- Turn off **About > Check for app updates on startup**. The in-app updater
  still looks at the upstream project's releases, not at this fork.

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
   paste the repository's address. It ends in `.json` or `.pb`.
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

> **Not merged yet ([#3](https://github.com/Wornox/Mangatan/pull/3)):**
> extensions built with Kotlin 2.4, such as Kavita 1.6.31, fail on Windows
> with "must be InterfaceMethodref constant".

## A synced title says "Source is not installed!"

Sync copies your library, not your extensions. Press **Add source** on the
warning. The app finds the source in your repositories, installs it and
reopens the chapter. Add the repository first if it has none. **Migrate**
moves the title to a different source instead.
