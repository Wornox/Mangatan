# The library of the Windows preview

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

## Android

This is for Windows only. An Android preview replaces the installed app, and uses
its library and its sync.
