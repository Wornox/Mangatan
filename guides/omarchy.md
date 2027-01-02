# Linux and Omarchy

Mangatan Sync is built for Linux on x64, for [Omarchy](https://omarchy.org)
(Arch Linux with Hyprland) first of all. Every build is started once on Arch
Linux in the cloud before it is published, in a Wayland desktop without a
graphics card. It should also run on other systems as new as Ubuntu 24.04, but
nobody checks that.

## What the app needs

Omarchy has everything except one package:

```sh
sudo pacman -S --needed webkit2gtk-4.1
```

On a plain Arch Linux, install these:

```sh
sudo pacman -S --needed webkit2gtk-4.1 mpv libsecret gnome-keyring python-gobject gtk4 libadwaita
```

Without a keyring such as `gnome-keyring`, the app works but cannot keep the
keys of [sync](sync.md).

## Try test builds: Mangatan Builds

Mangatan Builds lists the [test builds](try-a-test-build.md) and starts the one
you pick, like the Windows app of the same name. It takes over the colors of
your Omarchy theme.

### Set up

```sh
curl -fL -o /tmp/mangatan-builds https://github.com/Wornox/Mangatan/releases/download/preview/mangatan-builds
python3 /tmp/mangatan-builds --install
```

This puts the program in `~/.local/bin` and **Mangatan Builds** in the launcher.
It changes nothing else. Run the same two lines again to update it.

### Use it

1. Open the launcher (`Super` + `Space`) and start **Mangatan Builds**.
2. Pick a build. The newest is at the top. **Merged** marks a build with
   everything merged so far; the others hold one pull request each. Only builds
   made for Linux are listed.
3. Read **What to test**, then press **Download and start**. The download is
   checked before it runs.

- If the app needs a package you do not have, the window shows the command that
  installs it.
- **On this PC** marks builds you already downloaded. They also start without a
  connection. **Remove download** or the bin at the top deletes them. The
  library of the test builds stays.
- One test build runs at a time, because they share one library.
- In a narrow tile, the list and the build are shown one after the other.

From a terminal:

| Command | What it does |
| --- | --- |
| `mangatan-builds --list` | Lists the builds |
| `mangatan-builds --start 302` | Downloads that build if needed and starts it |
| `mangatan-builds --check` | Says which packages are missing for the newest build on this PC |
| `mangatan-builds --uninstall` | Takes the app out of the launcher again |

### Its own library

A test build keeps its library, settings and extensions in
`~/.local/share/MangatanPreview/profile`, apart from an installed Mangatan or
Mangayomi, and never syncs. It also keeps its passwords apart in the keyring,
and both apps can be open together. To fill it, see
[the preview's library](preview-library.md).

To remove everything, run `mangatan-builds --uninstall` and delete
`~/.local/share/MangatanPreview`. That also deletes the test library.

### Window rules

Test builds have the window class `mangatan-preview`, their title is
**Mangatan Sync Preview** with the build number, and Mangatan Builds has the class
`io.github.wornox.MangatanBuilds`. Use these in `~/.config/hypr/` if you want
them to float or open on a certain workspace.

## Install the real app

Releases after 1.0.3 have a file `Mangatan-Sync-<version>-linux-x64.tar.gz` on
the [releases page](https://github.com/Wornox/Mangatan/releases/latest).

1. Unpack it where it may stay, for example in `~/.local/opt`:

   ```sh
   mkdir -p ~/.local/opt
   tar -xzf Mangatan-Sync-*-linux-x64.tar.gz -C ~/.local/opt
   ```

2. Start `~/.local/opt/Mangatan-linux-x64/mangayomi`.

To update, close the app, delete the folder `Mangatan-linux-x64` and unpack the
new file. The library is not in that folder. It is in `Mangatan` or `Mangayomi`
in your Documents folder, or in your home folder when there is no Documents
folder. An original Mangatan or Mangayomi on the same PC uses the same one.

Extensions that need the
[extension server](getting-started.md#extension-server-mihon-extensions-on-desktop)
work as on Windows: the app downloads it.

## When something does not work

- **The app closes right away.** Mangatan Builds shows its last words. The whole
  text is in `~/.local/share/MangatanPreview/last-run.log`.
- **The window stays black or flickers.** Start it once with
  `GDK_BACKEND=x11 mangatan-builds --start <build>`. If that helps, say so in the
  report.
- **The novel reader or a web page is empty**, mostly with an NVIDIA card: start
  it with `WEBKIT_DISABLE_DMABUF_RENDERER=1 mangatan-builds --start <build>`.
