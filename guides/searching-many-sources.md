# Searching many sources

Global search asks all your sources at the same time. Results appear as each
source answers, so a slow or blocked site does not hold up the others.

## How to use it

1. Open **Browse**. It starts on the **Search** tab, next to **Sources** and
   **Extensions**. Pick manga, anime or novels above the tabs. On a TV, use the
   global search button instead.
2. Type a title and submit it. Until you search, you see the **Populars** of
   each source, see below.
3. Sources whose site blocked the request are listed under the results, see
   [blocked sources](blocked-sources.md).
4. At the bottom are two more lists. **Failed** holds sources that gave an
   error, with the error under the name. **No results** holds sources that
   answered without a good match. Tap a source to open its own search.

## Only good matches

Many sites also return titles that share one word with your search, or nothing
at all. The app hides those.

- A title is shown when it has every word you typed. Capitals, punctuation,
  accents and spaces do not matter, and a small typing mistake in a longer word
  is fine: `mr zombie` finds "Mr. Zombie", `spiderman` finds "Spider-Man".
- The title itself comes first, then longer titles that contain it.
- A source with only other titles is listed at the bottom, with how many it
  returned. Tap it to see them on the source's own page, which hides nothing.
  Tapping the name of a source with results does the same.

**What this can miss.** A source gives the app one name per title. If it lists
the title under another name, such as the Japanese one while you typed the
English one, the app cannot tell it from a wrong result and hides it. The same
goes for searching by author. Open the source from the list at the bottom, or
search the other name.

Each source is searched with its own default filters. Webtoons, for example,
searches only its originals. To find fan series, open Webtoons and set its
**Search Type** filter to Canvas.

There is nothing to set up. **Migrate** and a source's own search page still
show everything the source returns.

## The Search tab

- Swipe or tap to move between **Search**, **Sources** and **Extensions**. Your
  search and its results stay while you look at the other tabs.
- The keyboard opens when you tap the search field, not before.
- A source you install, update, hide or turn on is taken in when you return to
  the tab. If you had searched for a title, all sources are searched again.
- Manga, anime and novels each have their own search. A media's sources are
  asked only once you open that media.

## Populars

Before you search, the screen shows what is popular on each source, for manga,
anime and novels.

- The lists are saved on the device. They show right away, also after closing
  the app, and the sources are not asked again.
- **Refresh**, at the top right, asks all sources for new lists. The old ones
  stay until the new ones arrive.
- Tapping a source opens its own page, which always loads the newest list. Only
  that source is asked, and its saved list is updated too.
- A source without a saved list is asked by itself. That happens the first time
  you open the screen, and when you add a source. If it fails, it is not asked
  again until you press **Refresh** or restart the app.
- A source that could not be refreshed keeps its old list and says "Could not
  refresh, showing the saved list".

The lists belong to one device. They are not part of sync or backups.

There is nothing to set up. The same applies when you **Migrate** a title: the
sources you can see on the screen are searched together.

## Choosing what is searched

- A source you turn off in **Browse > Sources** is not searched.
- **Settings > Browse > Only include pinned sources** searches just the ones
  you pinned.

## What still takes turns

- **Languages of one extension.** The extension server handles one request per
  extension at a time.
- **Novel sources.** Four are searched at a time.
- **The first search after starting the app** can take longer, because each
  extension has to be loaded once.

A source that does not answer within about a minute is listed as failed. If the
connection breaks before that, as can happen on a VPN or mobile network, it is
tried once more by itself.

## What the failed list says

| Text | What it means |
| --- | --- |
| The site could not be reached | It is offline, moved, or blocked on your network. If it stays that way for days, uninstall the source |
| The site answered with an error (HTTP 500 and up) | The site is broken or overloaded. Try later |
| The site answered with an error (HTTP 429) | Too many requests. Wait a few minutes |
| The extension may need an update | The site changed or moved, and the extension no longer understands it. Update it, or use another source |
| Anything else | The extension's own message, such as a server address that is not set |

Tap a source to open it and see the whole error.

## With a VPN

You can leave a VPN on. Sites that refuse its address are listed as blocked or
failed, and the others are not held up. Android runs one VPN at a time, so a
server of your own that you reach over Tailscale, such as Kavita, can't be
reached while another VPN is on.
