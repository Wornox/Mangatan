# Choosing folders

Where the app keeps your library, downloads, backups and the Mihon extension
server, and how to put them somewhere else.

## Set it up

1. On the welcome screen press **Choose folders**. If the app is already set
   up, open the screen again with **Settings > General > Show the welcome
   screen**.
2. Press a line and pick a folder. The line shows the folder in use.
3. Press **Done**.

The arrow at the end of a line goes back to the default folder.

| Line | What is in it | Windows | Android |
| --- | --- | --- | --- |
| **Library and app data** | Library, reading progress, settings, logs, local titles | yes | no |
| **Download location** | Downloaded chapters and episodes | yes | yes |
| **Backup location** | Automatic backups | yes | yes |
| **Mihon extension server** | The server that runs Mihon extensions | yes | not needed |

Android keeps the library in storage that belongs to the app, so it cannot be
moved. Android TV has no **Choose folders**. **Download location** and
**Backup location** are also in **More > Data and storage**.

## The default folders

On Windows a new library goes to `C:\Users\<your name>\MangatanSync-data`, with
`downloads`, `backup` and `extension_server` inside it.

A library that already exists stays where it is. The app looks in this order:

1. The folder you chose.
2. `MangatanSync-data`, and the `Documents` folder inside it.
3. `Documents\Mangatan`, then `Documents\Mangayomi`.

If none has a library, it starts one in `MangatanSync-data`.

## Changing the library's folder

The app asks first, then restarts.

- If the folder has a library, the app opens it.
- If not, the app starts an empty library there and shows the welcome screen
  again. The other folders you chose come along.
- If the folder has other files in it, the app makes a `Mangatan` folder inside.

**Your current library is not moved.** To take it along, make a
[backup](backup-and-data.md) first and restore it after the restart. The old
library stays in its folder, and choosing that folder again brings it back.

Do not choose the app's own folder, because an update replaces it: the app
refuses it. Avoid folders that OneDrive or another program synchronizes, which
can damage an open library.

Dictionaries, OCR models and the image cache stay in Windows' `AppData`.

## The other folders

These apply at once. Files that are already there are not moved.

- **Downloads** go into `Mangatan\downloads` inside the folder you pick.
  Chapters downloaded before no longer count as downloaded until you move the
  old `downloads` folder there.
- **Mihon extension server:** the app uses the server in that folder, or
  downloads one, which needs the internet. You can delete the old
  `extension_server` folder if no other app uses it.

## "Failed to start Mangatan"

If the library's folder is missing, for example because its drive is not
connected, the app says so instead of starting an empty library. Connect the
drive and press **Try again**, or press **Use the default folder**.

## In a preview

A Windows [preview](preview-library.md) keeps its library in its own profile, so
its default is not `MangatanSync-data`. It only opens a library that a preview
started, and refuses the folder of your real one.
