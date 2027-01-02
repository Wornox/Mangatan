#!/usr/bin/env python3
"""Asks the sites of the recommended manga sources directly, without the app.

For telling a source that does not have a title from one that is blocked, gone,
or read wrongly by its extension. Sends the same search address as the
extension, once per title, and answers no checks.
Usage: sites.py TITLE...
"""

import json
import re
import sys
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from html import unescape
from urllib.parse import quote, quote_plus, urlparse

import requests
from bs4 import BeautifulSoup

LISTS = [
    "https://raw.githubusercontent.com/mangayomi-forked/mangayomi-extensions/main/index.json",
    "https://raw.githubusercontent.com/Mallyd11/mangayomi-anime-extensions/main/index.json",
]
AGENT = "Mozilla/5.0 (Linux; Android 14; Pixel 6) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36"

# Kind of extension: the address it searches, and what it takes for a result.
KINDS = {
    "madara": ("/?s={q}&post_type=wp-manga", "div.c-tabs-item__content"),
    "mangareader": ("/?s={q}&page=1", ".utao .uta .imgu, .listupd .bs .bsx, .listo .bs .bsx"),
    "mangabox": ("/search/story/{under}?page=1", ".story_item, .search-story-item, .list-story-item, .story-item"),
    "mmrcms": ("/search?query={q}", None),
    "nepnep": ("/search/", None),
    "Weeb Central": (
        "/search/data?limit=32&offset=0&author=&text={q}&sort=Best%20Match&order=Descending&official=Any"
        "&display_mode=Full%20Display",
        "article",
    ),
    "Webtoons": ("/en/search/originals?keyword={plus}&page=1", "ul.webtoon_list li"),
    "ManhwaZ": ("/search?s={q}&page=1", ".page-item-detail"),
    "Mangapill": ("/search?q={q}", "a[href^='/manga/']"),
}


def ask(source, title):
    kind = KINDS.get(source["name"]) or KINDS.get(source["typeSource"])
    path, selector = kind or ("", None)
    path = path.format(q=quote(title), plus=quote_plus(title), under=re.sub(r"\W+", "_", title.lower()))
    try:
        answer = requests.get(source["baseUrl"] + path, headers={"User-Agent": AGENT}, timeout=25)
    except requests.RequestException as error:
        reason = str(error)
        for sign in ("Name or service", "No address", "refused", "timed out", "certificate", "reset", "SSL"):
            if sign.lower() in reason.lower():
                reason = sign
        return f"no connection ({reason[:60]})"
    page = BeautifulSoup(answer.text, "html.parser")
    name = page.title.get_text(strip=True)[:50] if page.title else ""
    notes = [str(answer.status_code)]
    if answer.headers.get("cf-mitigated"):
        notes.append("Cloudflare " + answer.headers["cf-mitigated"])
    elif "you have been blocked" in answer.text.lower():
        notes.append("Cloudflare block")
    before, after = urlparse(source["baseUrl"]).hostname, urlparse(answer.url).hostname
    if before != after:
        notes.append(f"moved to {after}")
    if kind and selector:
        found = page.select(selector)
        hits = [f for f in found if title.lower() in (unescape(f.get_text(" ")) + str(f)).lower()]
        notes.append(f"{len(found)} results, {len(hits)} with the title")
    elif kind:
        notes.append(f"title {len(re.findall(re.escape(title), answer.text, re.I))} times in the page")
    return ", ".join(notes) + f" [{name}]"


def main():
    sources = {}
    for url in LISTS:
        with urllib.request.urlopen(url) as answer:
            for source in json.load(answer):
                if source["lang"] in ("en", "all") and not source["isNsfw"]:
                    sources.setdefault(source["name"].lower(), source)
    ordered = sorted(sources.values(), key=lambda s: s["name"])

    def report(source):
        return "\n".join([f"{source['name']} ({source['typeSource']}, {source['baseUrl']})"]
                         + [f"    {title}: {ask(source, title)}" for title in sys.argv[1:]])

    with ThreadPoolExecutor(12) as pool:
        for text in pool.map(report, ordered):
            print(text, flush=True)


if __name__ == "__main__":
    main()
