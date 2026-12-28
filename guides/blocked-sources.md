# Blocked sources and Cloudflare

Some sites put a Cloudflare check in front of their pages. The app opens the
page in the background and lets the check run. Many pass by themselves within
a few seconds, and the source then answers as usual. There is nothing to set
up.

The app never clicks anything for you. A check that wants a person needs you.

## In a search

Blocked sources get their own list under the results, apart from the sources
that found nothing. The rest of the search does not wait for them.

| What the list says | What it means | What to do |
| --- | --- | --- |
| Checking the page in the background | The automatic check is running, two sites at a time | Wait. The source moves to the results when it passes |
| Cloudflare wants a person to check | The check did not pass within 15 seconds. It is tried once more by itself | Wait a little, or tap it and do what the page asks. The page closes by itself and the source is asked again |
| The site itself blocks this connection | The site shows "you have been blocked" or a similar page instead of a check, so there is nothing to pass | Try another network: mobile data instead of Wi-Fi, or the VPN off if you use one, or on if you don't. If it stays, use another source. The app does not get around such a block |
| The site has no page at this address (404) | The site is there, but not the page the source asked for | Update the extension. The site may have changed, or it answers a search without results this way |
| The site's page did not open in time | Nothing loaded within 15 seconds | Tap it to try it yourself, or search again later |
| The page opens in a browser, but the site still blocks the app | The check passed or was not needed, and the site turns the app away all the same | Try later, or use another source |

A site that moved to another address is followed there once its page has opened,
in the background or when you tap the source. That lasts until you close the app.

## Outside a search

- When you open a source and its check wants a person, the page opens by
  itself, once per site until you restart the app. It closes when the check
  passes.
- **Resolve challenge** on a message opens the same page, which also closes by
  itself.

## If checks keep failing

- Turn off a VPN and try again. Some of them make Cloudflare stricter.
- **Settings > General > Cloudflare bypass proxy** takes the address of a
  FlareSolverr or Byparr server, if you run one. It then replaces the check in
  the app.
- On Linux the app cannot check pages by itself, so only the proxy works.
- **About > Share logs** has a line for each check with how it ended, and
  whether the source answered after it. It names the site, but holds no cookies.
