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
| Cloudflare wants a person to check | The check did not pass within 15 seconds | Tap it and do what the page asks. The page closes by itself and the source is asked again |
| The site refused the request | The site blocks without offering a check | Tap to look at the page. A sign-in may help. Go back to ask the source again |
| Passed the check, but the site still blocks the app | The page opens in a browser, but the site turns the app away | Try later, or use another source |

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
  whether the source answered after it.
