# When a chapter does not load

Sites sometimes drop the connection just as the app asks for the next page.
The app now asks again by itself, so most of these chapters simply open.

## What it does

- It repeats the request straight away on a new connection, and once more after
  a second. You do not have to press **Retry**.
- It covers the sources that use the app's own connection: page lists, chapter
  lists, covers and pages. Mihon extensions on Windows and Android make their
  own connections and are not changed.
- It only repeats requests that read something. Requests that send something,
  such as a login, are never sent twice.

## Set up

Nothing to set up. It is always on.

## If a chapter still fails

- **"The site closed the connection without answering"** means that all three
  tries were dropped. The site is overloaded, or it refuses the app. Wait a
  minute and press **Retry**, or open **Webview** to see if the site works.
- **"The site no longer has this chapter"** means that the site answered "page
  not found". It removed the chapter or the whole manga, for example at the
  request of the copyright holder. Look for the manga on another source. For
  Mihon extensions the message can be different.
- Other messages have another cause. A repeat does not help there.
