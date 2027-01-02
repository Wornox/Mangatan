#!/usr/bin/env python3
"""Adds a build to the public "preview" pre-release.

The page keeps the newest builds of each platform. builds.json lists them for
the Mangatan Builds apps (tool/preview_app*), and
the page's own text lists them too. Titles and test notes come from the pull request.

Usage: publish.py PLATFORM FILE, with GH_TOKEN, GH_REPO and SHA set, RUN_ID,
and PR for a pull request's build. PLATFORM is windows, linux, android for the APK that
updates the real app, or androidPreview for the one that installs next to it.
"""

import datetime
import hashlib
import json
import os
import re
import subprocess
import sys
import tarfile
import time
import zipfile

TAG = "preview"
KEEP = 15
LIST = "builds.json"
# The page has no file for a moment while it is replaced. The app then reads this
# one, which is replaced later.
COPY = "builds-copy.json"
NAMES = {
    "windows": "Mangatan-windows-build{build}-{source}-{run}.zip",
    "linux": "Mangatan-linux-build{build}-{source}-{run}.tar.gz",
    "android": "Mangatan-android-build{build}-{source}-{run}.apk",
    "androidPreview": "Mangatan-preview-android-build{build}-{source}-{run}.apk",
}
LINKS = {
    "windows": "Windows",
    "linux": "Linux",
    "android": "Android, updates your real app",
    "androidPreview": "Android preview, installs next to your real app",
}
INTRO = (
    "Automatic test builds of this fork, newest first. Not a release, and not an "
    "official Mangatan or Mangayomi build.\n\n"
    "**Windows:** [download Mangatan Builds]"
    "(https://github.com/{repo}/releases/download/preview/MangatanBuilds.exe), "
    "which lists these builds and starts the one you pick.\n"
    "**Linux (Omarchy, Arch):** [download Mangatan Builds]"
    "(https://github.com/{repo}/releases/download/preview/mangatan-builds), "
    "which does the same. [How to set it up]"
    "(https://github.com/{repo}/blob/claude/wizardly-darwin-faf2xi/guides/omarchy.md).\n"
    "**Android:** [download Mangatan Builds]"
    "(https://github.com/{repo}/releases/download/preview/MangatanBuilds.apk), "
    "which does the same for the Android previews. They install next to the real app. "
    "The other Android builds below update the real app, and the phone refuses one "
    "with a lower number than the one installed.\n"
)


def gh(*args, check=True, text=True):
    done = subprocess.run(["gh", *args], capture_output=True, text=text)
    if check and done.returncode:
        raise RuntimeError(f"gh {' '.join(args[:3])}: {done.stderr}")
    return done.stdout if not done.returncode else None


def section(body, heading):
    """The text under a heading, without Markdown that would show as symbols."""
    found = re.search(
        rf"^#+[ \t]*{heading}[ \t]*$(.*?)(?=^#+[ \t]|^---[ \t]*$|\Z)",
        body.replace("\r", ""),
        re.M | re.S | re.I,
    )
    if not found:
        return ""
    text = re.sub(r"<!--.*?-->", "", found[1], flags=re.S)
    text = re.sub(r"\[([^\]]+)\]\([^)]*\)", r"\1", text)
    text = re.sub(r"\*\*|`", "", text)
    text = re.sub(r"^(\s*)[-*] ", r"\1• ", text, flags=re.M)
    text = re.sub(r"^https://claude\.ai/\S+$|^🤖.*$", "", text, flags=re.M)
    return re.sub(r"\n{3,}", "\n\n", text).strip()


def plain_title(title):
    title = re.sub(r"^\w+(\([^)]*\))?!?:\s*", "", title)
    return title[:1].upper() + title[1:]


def merge(builds, entry, platform):
    """Puts the entry in the list. Returns the list and the files it let go."""
    same = next((b for b in builds if b["run"] == entry["run"]), None)
    if same:
        same.update(entry)
    else:
        builds.append(dict(entry))
    builds.sort(key=lambda b: (b["build"], b["date"]), reverse=True)
    gone = []
    # Pushing again without a new build number replaces the build before it.
    again = [b for b in builds if platform in b and b["run"] < entry["run"]
             and (b["pr"], b["build"]) == (entry["pr"], entry["build"])]
    for old in again:
        gone.append(old.pop(platform)["url"].rsplit("/", 1)[1])
    for old in [b for b in builds if platform in b][KEEP:]:
        gone.append(old.pop(platform)["url"].rsplit("/", 1)[1])
    return [b for b in builds if any(p in b for p in NAMES)], gone


def page_text(builds, repo):
    parts = [INTRO.format(repo=repo)]
    for b in builds:
        source = f"#{b['pr']}" if b["pr"] else "merged"
        links = " · ".join(
            f"[{text}]({b[p]['url']})" for p, text in LINKS.items() if p in b
        )
        parts.append(f"### Build {b['build']}: {b['title']} ({source})\n{links}\n")
        if b["test"]:
            parts.append(f"What to test:\n\n{b['test']}\n")
    return "\n".join(parts)[:120000]


def assets():
    found = json.loads(gh("release", "view", TAG, "--json", "assets"))["assets"]
    return {a["name"] for a in found}


def read_list():
    # Another job may be replacing the file right now. Taking that for an empty
    # list would lose every build, so only a page without builds may have none.
    for _ in range(10):
        text = gh("release", "download", TAG, "-p", LIST, "-O", "-", check=False)
        if text:
            return json.loads(text)["builds"]
        if not any(n.startswith(tuple(name.split("{")[0] for name in NAMES.values()))
                   for n in assets() - {os.environ.get("NEW_FILE")}):
            return []
        time.sleep(3)
    raise RuntimeError(f"{LIST} is missing from the page")


def describe(repo, sha, pr):
    pull = None
    if pr:
        pull = json.loads(gh("api", f"repos/{repo}/pulls/{pr}"))
    else:
        merged = [p for p in json.loads(gh("api", f"repos/{repo}/commits/{sha}/pulls")) if p["merged_at"]]
        pull = merged[0] if merged else None
    if not pull:
        return "Everything merged so far", "", ""
    body = pull["body"] or ""
    title = plain_title(pull["title"])
    if not pr:
        title = f"Everything merged so far, up to: {title}"
    return title, section(body, "What to test"), section(body, "What this changes")


def publish(platform, path, repo, sha, run, pr, build, words, date):
    title, test, changes = words
    name = NAMES[platform].format(build=build, source=f"pr{pr}" if pr else "merged", run=run)
    os.environ["NEW_FILE"] = name
    if gh("release", "view", TAG, check=False) is None:
        gh("release", "create", TAG, "--prerelease", "--latest=false", "--target", sha,
           "--title", "Test builds", "--notes", "", check=False)
    if os.path.basename(path) != name:
        target = os.path.join(os.path.dirname(os.path.abspath(path)), name)
        os.rename(path, target)
        path = target
    gh("release", "upload", TAG, path, "--clobber")
    with open(path, "rb") as f:
        sha256 = hashlib.file_digest(f, "sha256").hexdigest()
    entry = {
        "run": run, "build": build, "pr": pr, "title": title, "date": date,
        "test": test, "changes": changes,
        platform: {
            "url": f"https://github.com/{repo}/releases/download/{TAG}/{name}",
            "size": os.path.getsize(path), "sha256": sha256,
        },
    }
    if platform == "windows":
        # The build itself says so, since older branches make builds without one.
        with zipfile.ZipFile(path) as z:
            entry["ownProfile"] = "own-profile.txt" in z.namelist()
    if platform == "linux":
        # Every Linux test build has one. Do not hand out one that would open
        # the real library.
        with tarfile.open(path) as t:
            if not any(n.endswith("/own-profile.txt") for n in t.getnames()):
                raise RuntimeError("the Linux build has no own-profile.txt")
    # The other platform's job may write the list at the same moment and drop
    # this entry, so look again a little later and repeat until it stays.
    for attempt in range(8):
        builds, gone = merge(read_list(), entry, platform)
        with open(LIST, "w", encoding="utf-8") as f:
            json.dump({"builds": builds}, f, ensure_ascii=False, indent=1)
        if gh("release", "upload", TAG, LIST, "--clobber", check=False) is not None:
            time.sleep(6 + 5 * attempt % 7)
            now = read_list()
            if any(b["run"] == run and platform in b for b in now):
                with open(COPY, "w", encoding="utf-8") as f:
                    json.dump({"builds": now}, f, ensure_ascii=False, indent=1)
                # Failing here only means that another job is writing a newer one.
                gh("release", "upload", TAG, COPY, "--clobber", check=False)
                with open("page.md", "w", encoding="utf-8") as f:
                    f.write(page_text(now, repo))
                gh("release", "edit", TAG, "--title", "Test builds", "--notes-file", "page.md")
                for old in set(gone) & assets():
                    gh("release", "delete-asset", TAG, old, "--yes", check=False)
                print(f"Published {name}")
                return
        time.sleep(2 + attempt)
    raise RuntimeError("could not add the build to the list")


def main():
    platform, path = sys.argv[1:]
    repo, sha = os.environ["GH_REPO"], os.environ["SHA"]
    pr = int(os.environ.get("PR") or 0)
    pubspec = gh("api", f"repos/{repo}/contents/pubspec.yaml?ref={sha}",
                 "-H", "Accept: application/vnd.github.raw")
    build = int(re.search(r"^version: .*\+(\d+)", pubspec, re.M)[1])
    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    publish(platform, path, repo, sha, int(os.environ["RUN_ID"]), pr, build,
            describe(repo, sha, pr), now)


if __name__ == "__main__":
    main()
