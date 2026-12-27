# Searching many sources

Global search asks all your sources at the same time. Results appear as each
source answers, so a slow or blocked site does not hold up the others.

## How to use it

1. Open **Browse** and tap the global search button.
2. Type a title and submit it. With an empty search you see what is popular on
   each source.
3. Sources whose site blocked the request are listed under the results, see
   [blocked sources](blocked-sources.md).
4. At the bottom are two more lists. **Failed** holds sources that gave an
   error, with the error under the name. **No results** holds sources that
   answered and do not have the title. Tap a source to open its own search.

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
