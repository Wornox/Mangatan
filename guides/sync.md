# Sync

Windows preview builds never sync, see
[the preview's library](preview-library.md).

Settings are under **Settings > Sync**. The fork's work is on **Mangayomi
native** sync with device pairing.

## Choose a sync mode

| Mode | Use it for |
| --- | --- |
| Mangayomi native | Pairing your devices with each other or with a Mangayomi sync server |
| Chimahon / SyncYomi compatible | Google Drive, WebDAV or SyncYomi, shared with Chimahon |

## Pair devices (native)

One device, or a server, is the host. The others pair with it.

**On the host app**

1. Open **Settings > Sync > Sync between your devices**.
2. Turn on **Host sync on this device**.
3. Press **Add a device**. It shows a QR code and a link.

**On the other device**

1. Open the same screen.
2. Under **Join a host**, choose **Scan the host's QR code** or **Paste a
   pairing link**.
3. On the host, press **Allow**.

A code works once and for a few minutes. Both devices must be able to reach
each other: the same network, or a VPN such as Tailscale. A hosting app must
be open for others to sync. For sync at any time, run the
[sync server](../server/README.md) and pair with it the same way.

No account or password is needed, and connections are encrypted. A host shows
its **Paired devices**, where you can remove one.

## Turn sync on

In **Settings > Sync**, turn on **Enable sync**.

## When it syncs

- **At app start**, a few seconds after opening, on Windows and Android. It
  needs **Enable sync** on and a device, server or account connected, nothing
  else: it runs even when **Auto sync** is off. With an app lock it waits until
  you unlock. If the host or server cannot be reached, it is skipped without a
  message, and the app works as usual.
- **Sync** in the main navigation syncs now. It shows a spinner while it
  works and a dialog with the reason if it cannot.
- **Sync progress** on the settings screen does the same. **Upload only** and
  **Download only** make one side overwrite the other, so read the warning.
- In native mode, finishing a chapter or episode, or adding or removing a
  library title, starts a sync a few seconds later.
- **Auto sync** runs on a timer, from every 1 minute to every 12 hours.

## What is synced

Titles, categories, chapters with read and bookmark state, history, tracking,
updates and most settings. **Downloads, extensions,
dictionaries, tracker logins and Local tracking stay on each
device.** When two devices change the same thing, the newest change wins.

Copies of one title from different sources, or from two languages of one
source, stay separate entries. Builds before 260 could mix them up, so
removing one from the library removed both. Update every device, and the sync
server if you run one. The next sync tells mixed-up copies apart. If a copy is
already gone, add it again.

Missing source after syncing? See
[getting started](getting-started.md#a-synced-title-says-source-is-not-installed).

## Chimahon-compatible sync

- **Google Drive** (desktop): sign in through the browser. Linux needs a
  keyring, see [requirements](../docs/linux_google_drive_sync.md). Chimahon's
  current sync format and its older single backup file both work. Use the same
  Google account as Chimahon and choose two-way sync: download-only stops when
  Chimahon has stored changes in the current format. See
  [what is synced](../docs/chimahon_sync_compatibility.md).
- **WebDAV** (desktop): address, user name and app password. The server must
  support strong ETags, see [WebDAV sync](../docs/webdav_chimahon_sync.md).
- **SyncYomi:** server address and API token.

**Media to sync** picks manga, anime or novels. **EPUB file transfer** also
copies the books themselves.

More detail: [how native sync works](../docs/sync.md).
