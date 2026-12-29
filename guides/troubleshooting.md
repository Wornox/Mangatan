# Troubleshooting

| Problem | What to do |
| --- | --- |
| "Source is not installed!" | Press **Add source**, see [getting started](getting-started.md#a-synced-title-says-source-is-not-installed) |
| "The Mihon bridge could not be started" | The [extension server](getting-started.md#extension-server-mihon-extensions-on-desktop) is missing or damaged, or its download did not finish. Check your connection and restart the app |
| An extension fails on Windows but works on Android | Check the [extension server](getting-started.md#extension-server-mihon-extensions-on-desktop) is running and up to date |
| "Something went wrong" on a chapter | See [when a chapter does not load](when-a-chapter-does-not-load.md) |
| Sync fails | Read the dialog. Check the host is open and reachable, and pair again if the device was removed |
| A site blocks requests | See [blocked sources](blocked-sources.md) |
| Lookup does nothing | See [tap to look up](tap-to-look-up.md#if-it-does-not-work) |
| The OCR button no longer hides the text | Since 1.0.3 it opens [a menu](ocr.md#the-ocr-menu-in-the-reader). Tap the page with two fingers to hide or show the text everywhere |
| One manga is not read by itself | Check [**OCR trigger for this manga**](ocr.md#another-trigger-for-one-manga). After **Remove OCR**, pick **Whole chapter OCR** |
| The app closes by itself on Windows while pictures load | Use build 274 or newer. 1.0.0 (build 271) was made with a Flutter version that can crash there |
| The app closes during video on Windows | Turn off **GPU video output** in the player's decoder settings |
| A downloaded episode has no sound | It was saved by 1.0.1 or older. Delete it and download it again, see [audio language and server](audio-and-server.md#downloads) |
| APK will not install over the old one | It has a lower build number or another signing key |
| The version went from 1.3.6 to 1.0.0 | That is right, see [version numbers](getting-started.md#version-numbers) |

## Reporting a problem

- **About > Error reports** keeps errors the app caught, with a likely cause.
  Copy one.
- **About > Share logs** sends recent activity, version and device details. On
  Windows it asks where to save them as a text file, which you can then attach.
  Turn on **Save logs across restarts** first for a crash.
- Note the build number, the device and the steps that lead to the problem.
  Check logs for private information before posting them anywhere public.
