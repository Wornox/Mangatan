# Try a test build

Every pull request into the work branch builds a preview for Windows and Linux,
and one for Android when somebody asks for it. Every merge builds the real app
for all three. The
newest 15 builds of each are on the public
[test builds page](https://github.com/Wornox/Mangatan/releases/tag/preview).
They are unfinished work. For finished versions, see
[getting started](getting-started.md#get-a-build).

## Windows: Mangatan Builds

Mangatan Builds is a small app that lists the test builds and starts the one you
pick. It needs Windows 10 or 11 and nothing else.

### Set up

1. Download
   [MangatanBuilds.exe](https://github.com/Wornox/Mangatan/releases/download/preview/MangatanBuilds.exe)
   and put it where you like, for example on the desktop.
2. Double-click it. If Windows shows a warning because the file is not signed,
   choose **More info**, then **Run anyway**.

### Use it

1. Pick a build on the left. The newest is at the top. **Merged** marks a build
   with everything merged so far; the others hold one pull request each.
2. Read **What to test** on the right.
3. Press **Download and start**. A download is about 110 MB and is checked
   before it runs.

- **On this PC** marks builds you already downloaded. They start straight away,
  also when you are offline. **Remove download** frees about 270 MB.
- **Delete all**, next to **Refresh**, deletes every downloaded build from the PC
  after asking. Libraries and settings stay, and so does a build that is open.
- Builds from 242 on have [a library of their own](preview-library.md) and never
  sync. Older ones are marked **Your real library**: they use the library in your
  Documents folder, the one the original Mangatan and Mangayomi use. Close those
  apps and make a backup before you start one.
- To remove everything, delete `MangatanBuilds.exe` and the folder
  `%LOCALAPPDATA%\MangatanPreview`.

## Linux: Mangatan Builds

The app of the same name for Omarchy and Arch Linux is described in
[Linux and Omarchy](omarchy.md#try-test-builds-mangatan-builds).

## Android: Mangatan Builds

The Android app of the same name lists the Android previews and installs the one
you pick. A preview is an app of its own, with a blue icon and the name
**Preview** and its number. It sits next to your real Mangatan Sync, with
[its own library](preview-library.md#android), and never syncs. The phone needs
Android 8 or later and a 64-bit ARM processor.

Android previews are not made by themselves. Ask for one when you want to check a
change on the phone, for example in the thread where the change was made.

### Set up

1. On the phone, download
   [MangatanBuilds.apk](https://github.com/Wornox/Mangatan/releases/download/preview/MangatanBuilds.apk)
   and open it. Allow the browser to install apps if Android asks.
2. Open **Mangatan Builds**. It has a grey icon.

### Use it

1. Tap a build. The newest is at the top, and **Installed** marks the one on the
   phone.
2. Read **What to test**.
3. Tap **Download and install**. A download is about 115 MB and is checked before
   Android asks whether to install it. The first time, Android also asks to allow
   Mangatan Builds to install apps.
4. Tap **Open**, or the blue icon on the home screen.

- One preview is on the phone at a time. Installing another replaces it and keeps
  the preview's library. You can also go back to an older build.
- The file is deleted after it is installed, so an older build is downloaded
  again.
- To remove the preview, uninstall it like any app and delete the folder
  `MangatanPreview` on the phone. Your real app is not affected.

### Update the real app

The finished versions are on the
[releases page](https://github.com/Wornox/Mangatan/releases/latest). To get merged
work before it is released: every merge also builds the real app. On the
[test builds page](https://github.com/Wornox/Mangatan/releases/tag/preview), tap
**Android, updates your real app** under the build you want. It keeps your data,
but make a backup first. Android refuses a build with a lower number than the one
on the phone, so you cannot go back to an older one.

## For whoever opens the pull request

Give the pull request text a section `## What to test` with short numbered steps,
before the build starts. The app and the page show it, together with the section
`## What this changes`.

For an Android preview, give the pull request the label `android preview`. To
build it again after more changes, remove the label and add it again. For
everything merged so far, start the workflow **Android preview** on the work
branch.
