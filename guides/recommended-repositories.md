# Recommended repositories

**+ Add recommended** adds the extension repositories known to work, so you
do not have to paste their addresses one by one.

## Use it

1. Open **Settings > Browse**.
2. Open **Manage Manga Repo URLs**, **Manage Anime Repo URLs** or **Manage
   Novel Repo URLs**. Each page has its own list.
3. Press **+ Add recommended**, next to **+ Add**.
4. Open **Browse > Extensions** and install what you want.

Repositories you already have are skipped, so pressing it again is safe. A
message names what was added. A repository that does not answer is not added
and is named too: try again later.

The button adds repositories only. It installs no extension and never
removes a repository. Extensions run inside the app, so install only those
you trust.

## The list

The list is [`assets/recommended_repos.json`](../assets/recommended_repos.json).
The app reads the current file from GitHub each time you press the button,
and uses the copy it was built with when GitHub cannot be reached. A change
to the file on the work branch therefore reaches the app without a new build.

| Repository | Status | Found at |
| --- | --- | --- |
| mangayomi-forked | Working | <https://github.com/mangayomi-forked/mangayomi-extensions> |
| Mallyd11 | Working | <https://github.com/Mallyd11/mangayomi-anime-extensions> |
| m2k3a | Not working (404) | |

Both working ones have a manga, an anime and a novel list. Repositories are
also announced at <https://github.com/Schnitzel5/sugoi-modules>.

### Change the list

Each entry under `manga`, `anime` and `novel` has:

- `name`: shown in the app.
- `url`: the address of the index file. It must start with `https://`.
- `status`: `working` or `not_working`. The button adds only `working` ones.
- `source`: the page the address comes from. Optional.
- `note`: anything worth remembering, such as the error. Optional.

When a repository stops working, set its status to `not_working` and keep
the entry. Setting it does not remove the repository from apps that already
have it: delete it there from its **⋮** menu.
