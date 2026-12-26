# Try a test build

Every pull request into the work branch builds the app for Windows. Every merge
builds it for Windows and Android. The newest 15 builds of each are on the public
[test builds page](https://github.com/Wornox/Mangatan/releases/tag/preview).
They are unfinished work. On Android, make a backup in the app before you try
one, because it replaces the installed app.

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

## Android

Android builds hold merged work only, not single pull requests.

1. On the phone, open the
   [test builds page](https://github.com/Wornox/Mangatan/releases/tag/preview)
   and tap **Android** under the build you want.
2. Open the file and allow the browser to install apps if Android asks.

It updates the installed app and keeps your data. Android refuses a build with a
lower number than the one on the phone, so you cannot go back to an older one.

## For whoever opens the pull request

Give the pull request text a section `## What to test` with short numbered steps,
before the build starts. The app and the page show it, together with the section
`## What this changes`.
