# Try the newest preview

Every pull request into the work branch builds the app for Windows and Android.
The newest build of each is on the public
[preview page](https://github.com/Wornox/Mangatan/releases/tag/preview). It is
unfinished work, so make a backup in the app before you try one.

## Windows: the launcher

`Mangatan-Preview.cmd` downloads the newest preview and starts it. It needs
Windows 10 or 11 and installs nothing.

1. Download
   [Mangatan-Preview.cmd](https://github.com/Wornox/Mangatan/releases/download/preview/Mangatan-Preview.cmd)
   and put it where you like, for example on the desktop.
2. Close Mangatan Sync if it is open.
3. Double-click the file. If Windows shows a warning because the file came from
   the internet, choose **More info**, then **Run anyway**.

Do the same each time you want to try a new build. If there is a newer one, it
is downloaded (about 110 MB) and checked first. If not, the one you already have
starts straight away, also when you are offline.

- The preview uses the same library and settings as the installed app, so do not
  have both open at once.
- Previews are kept in `%LOCALAPPDATA%\MangatanPreview`. Older ones are removed
  by themselves. To remove the launcher, delete that folder and the file.

## Android

1. On the phone, open the
   [preview page](https://github.com/Wornox/Mangatan/releases/tag/preview) and
   download `Mangatan-android-arm64.apk`.
2. Open the file and allow the browser to install apps if Android asks.

It updates the installed app and keeps your data. Android refuses a build with a
lower number than the one on the phone.
