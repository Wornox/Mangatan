# The library of a preview

This page is about Windows first. What differs is under [Linux](#linux) and
[Android](#android).

A Windows preview build keeps its own library, settings and extensions, apart
from every Mangatan or Mangayomi on the PC. It can be open next to them. Its
window is called **Mangatan Sync Preview** with the build number, for example
**Mangatan Sync Preview 242**. All preview builds share this one library.

## Copy your library into it

A new preview library is empty. To test with your own titles:

1. Close the app whose library you want to copy.
2. In the preview, open **More** and press **Copy my library to this preview**.
   On the first start, the button is also on the welcome page.
3. Check the folder after **From**. The preview suggests the library used last
   that has a folder of its own in your user folder. To take another one, press
   **Choose folder** and pick the folder that has `Documents` and `AppData` in
   it, or the `Mangayomi` or `Mangatan` folder itself.
4. Turn on **Also copy downloads** if you need the downloaded chapters.
5. Press **Copy**, then **Restart now**.

The preview only reads your library. If the app that uses it is open, or opens
during the copy, nothing is copied. Copying again replaces everything in the
preview's library.

## What is left out

- **Sync.** The server, the pairing and all other sync settings are removed, and
  preview builds refuse to sync at all. So a preview cannot change your server
  or your other devices.
- **Tracker logins**, such as AniList, because reading in the preview would
  change your real lists. You can log in again in the preview if you want that.
- **Web logins and caches.** Some sources may ask you to log in again.

Books and videos in your own folders are not copied. The preview opens them where
they are, but does not delete them.

## Where it is

The library is in `%LOCALAPPDATA%\MangatanPreview\profile`. To start with an
empty one, close the preview and delete that folder.

A build is a preview because of the file `own-profile.txt` next to
`mangayomi.exe`. Without that file, the same build is the normal app and uses the
real library, so do not delete it.

## Linux

A Linux preview works like the one on Windows, with its own window name, library
and copy button.

- The library is in `~/.local/share/MangatanPreview/profile`, and the file
  `own-profile.txt` is next to `mangayomi`.
- The copy button suggests the library in your `Documents` folder or your home
  folder. If your Documents folder has another name, press **Choose folder**.
- Passwords the preview saves go into your keyring under names of their own, so
  they never replace those of the real app.

## Android

An Android preview is an app of its own, called **Preview** and its number, with
a blue icon. Android keeps its library, settings and extensions apart from the
real app's. Downloads, backups and local titles are in the folder
`MangatanPreview` on the phone, and saved pictures in `Pictures/MangatanPreview`.
The real app uses `Mangayomi` for these. All previews share one library.

Android does not let one app read another's library, so there is no copy button.
Use a backup instead:

1. In the real app, open **More > Data and storage** and press **Create backup**.
2. In the preview, press **Restore a backup** on the welcome page, or **Restore
   backup** under **More > Data and storage**, and pick that file.

The preview never syncs. It also leaves out what a backup holds of the real
app's tracker logins, download location and backup location. Downloaded chapters
are not in a backup.

- The preview asks for access to all files when it first has to write to its
  folder, just as the real app does.
- "Add repository" links from websites open in the real app. In the preview, add
  the address by hand or restore a backup.
- If you log in to a tracker, Android may ask which app to continue with. Choose
  the one you are logging in to.
