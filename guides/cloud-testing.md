# Try a build in the cloud

The workflow **Try in the cloud** runs the app on a throwaway machine of GitHub,
walks through it with a list of steps and takes screenshots. It finds crashes
and broken screens before a build is tried on a real phone or PC.

It costs nothing for a public repository, and nothing it does is published to
Mangatan Builds. Its log and screenshots can be seen by anyone, so **never put a
personal library, account or address in it**. The app starts empty.

## Start it

1. Start the workflow on a branch that has it, by hand or with
   `gh api -X POST repos/OWNER/REPO/actions/workflows/ID/dispatches`.
2. Fill in:

| Field | Meaning |
| --- | --- |
| `platform` | `android`, `windows`, or `sites` to ask the sites of the recommended manga sources without the app |
| `steps` | A file in `tool/cloud_try/steps`, without `.txt` |
| `ref` | Android: the branch or commit to build |
| `apk-run` | Android: the number of an earlier run, to use its APK again |
| `build` | Windows: a build number on the preview page. Empty takes the newest |

- **Android** builds its own copy first, which takes about 15 minutes, because the
  published APKs are for ARM phones and do not start on an emulator there. With
  `apk-run` it skips that. A copy is kept for 7 days.
- **Windows** takes the zip that is already on the preview page and needs about
  2 minutes.

The screenshots are in the file **screenshots** of the run. Smaller copies are in
the log as base64, next to the words on each screen.

## Write steps

One step per line. Lines with `#` are ignored. Names are the words on the screen,
as a regular expression that fits a whole line of them. A text of several lines
is also seen as one line, joined with ` / `.

| Step | What it does |
| --- | --- |
| `tap Next` | Waits up to a minute for it, then taps it |
| `tap? Next` | Taps it only if it is there now |
| `tapat 50 80` | Taps at 50 % of the width and 80 % of the height |
| `tap \(field\).*` | Android: taps the text field, which has no name while it is empty |
| `swipe left` | Moves the page sideways, `right` for the other way |
| `wait Library` | Waits up to two minutes for it |
| `scroll`, `scroll up` | Scrolls once |
| `readall results` | Screenshots from here to the bottom of the page |
| `scrollto About` | Scrolls until it is on the screen |
| `install MangaDex` | Presses Install in that row of the extension list |
| `type One Piece`, `enter`, `back` | Keys |
| `pause 5` | Waits 5 seconds |
| `shot library` | A screenshot and the words on it |
| `film 40 search` | Screenshots for 40 seconds |
| `network start`, `network stop` | Android: lists which sites were asked, and when |
| `applog Cloudflare` | Android: lines of the app's own log. Turn on **More > About > Save logs across restarts** first |
| `restart` | Android: closes the app and opens it again |
| `include start` | Runs the steps of another file |

A step that does not work ends the run with a screenshot of what was there.

`tour` works on both platforms and is a good first check of any build.

## What it cannot tell

- How fast the app is. The machine has no graphics card.
- Whether a Cloudflare check would pass on your phone. Sites trust a data centre
  less than a home connection.
- Anything that depends on your own library or accounts, or on ARM code.

Those stay with a real phone and PC, see [Try a test build](try-a-test-build.md).
