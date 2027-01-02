#!/usr/bin/python3
"""Tries the app and a test build on a real Wayland desktop.

Usage: try.py SHOTS [ARCHIVE], inside a running sway. ARCHIVE is a test build
from .github/actions/build-linux; without it, the newest one of the public page
is used. Writes screenshots to SHOTS. Needs an empty XDG_DATA_HOME.
"""

import functools
import hashlib
import http.server
import importlib.util
import json
import subprocess
import sys
import tempfile
import threading
import time
from importlib.machinery import SourceFileLoader
from pathlib import Path

HERE = Path(__file__).resolve().parent
SHOTS = Path(sys.argv[1])
ARCHIVE = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else None

sys.dont_write_bytecode = True
loader = SourceFileLoader("mangatan_builds", str(HERE / "mangatan-builds"))
app = importlib.util.module_from_spec(importlib.util.spec_from_loader(loader.name, loader))
loader.exec_module(app)


def serve(folder):
    handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=folder)
    handler.func.log_message = lambda *_: None
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return f"http://127.0.0.1:{server.server_port}"


def local_source():
    """A page like the public one, with ARCHIVE as the newer of two builds."""
    folder = Path(tempfile.mkdtemp())
    (folder / "build.tar.gz").symlink_to(ARCHIVE)
    address = serve(folder)
    with open(ARCHIVE, "rb") as f:
        digest = hashlib.file_digest(f, "sha256").hexdigest()
    one = {
        "run": 2, "build": 9002, "pr": 7, "title": "A build to try", "date": "2027-01-01T12:00:00Z",
        "test": "1. Open More.\n2. It says Preview.", "changes": "Nothing.", "ownProfile": True,
        "linux": {"url": f"{address}/build.tar.gz", "size": ARCHIVE.stat().st_size, "sha256": digest},
    }
    damaged = one | {"run": 1, "build": 9001, "pr": 0, "title": "A damaged download",
                     "linux": one["linux"] | {"sha256": "0" * 64}}
    windows = one | {"run": 3, "build": 9003, "title": "Only for Windows"}
    windows["windows"] = windows.pop("linux")
    (folder / "builds-copy.json").write_text(json.dumps({"builds": [damaged, one, windows]}))
    return f"{address}/builds.json"  # Missing, as while a build is published.


def windows_on_screen():
    tree = json.loads(subprocess.run(["swaymsg", "-t", "get_tree"], capture_output=True, text=True).stdout)
    found, todo = {}, [tree]
    while todo:
        node = todo.pop()
        todo += node.get("nodes", []) + node.get("floating_nodes", [])
        if node.get("app_id"):
            found[node["app_id"]] = node["name"]
    return found


def shot(name):
    subprocess.run(["grim", SHOTS / f"{name}.png"], check=True)


def steps(window, store):
    """Yields what to wait for: a text, seconds and a test."""
    yield "the list", 60, lambda: window.refresh.get_sensitive()
    print("list:", window.note.get_label(), [b["build"] for b in window.builds])
    assert window.builds, "no Linux builds"
    yield "the window", 20, lambda: app.APP_ID in windows_on_screen()
    began = time.monotonic()
    yield "drawing", 5, lambda: time.monotonic() - began > 2
    shot("1-list")

    if ARCHIVE:
        assert [b["build"] for b in window.builds] == [9002, 9001]
        window.rows.select_row(window.rows.get_row_at_index(1))
        window.start.emit("clicked")
        yield "the damaged download", 90, lambda: window.stop is None
        assert "damaged" in window.status.get_label(), window.status.get_label()
        assert not store.downloaded()
        window.rows.select_row(window.rows.get_row_at_index(0))

    window.start.emit("clicked")
    yield "the download", 300, lambda: window.stop is None
    print("start:", window.status.get_label())
    assert "is starting" in window.status.get_label(), window.status.get_label()
    yield "the app's window", 60, lambda: "mangatan-preview" in windows_on_screen()
    title = windows_on_screen()["mangatan-preview"]
    print("title:", title)
    assert title.startswith("Mangatan Sync Preview "), title
    profile = store.root / "profile/library-0/documents"
    yield "its library", 60, lambda: list(profile.glob("*/databases/mangayomiDb.isar"))
    began = time.monotonic()
    yield "its first page", 20, lambda: time.monotonic() - began > 12
    shot("2-app")
    assert store.open_builds(), store.last_words()
    for name in ("Mangatan", "Mangayomi"):
        for folder in (app.HOME, app.HOME / "Documents"):
            assert not (folder / name).exists(), "the app used the real library"

    window.start.emit("clicked")
    yield "the refusal", 20, lambda: window.stop is None
    assert "Another test build is open" in window.status.get_label(), window.status.get_label()
    window.remove.emit("clicked")
    assert "is open" in window.status.get_label(), window.status.get_label()
    shot("3-open")

    subprocess.run(["swaymsg", '[app_id="mangatan-preview"] kill'], check=True, capture_output=True)
    yield "the app to close", 30, lambda: not store.open_builds()

    store.source = "http://127.0.0.1:9/builds.json"
    window.reload()
    yield "the offline list", 30, lambda: window.refresh.get_sensitive()
    assert len(window.builds) == 1 and "still start" in window.note.get_label(), window.note.get_label()
    shot("4-offline")
    window.remove_all()
    yield "deleting", 30, lambda: window.stop is None
    assert not store.downloaded() and profile.exists()
    print("log of the app:", store.last_words(), sep="\n")


def main():
    SHOTS.mkdir(parents=True, exist_ok=True)
    store = app.Store(local_source() if ARCHIVE else app.LIST_URL)
    result = ["the window did not open"]

    def on_open(window):
        from gi.repository import GLib

        run = steps(window, store)
        waiting = [None]

        def tick():
            try:
                if waiting[0]:
                    what, end, test = waiting[0]
                    if not test():
                        if time.monotonic() > end:
                            raise AssertionError(f"timed out: {what}\n{window.status.get_label()}\n{store.last_words()}")
                        return True
                what, seconds, test = next(run)
                waiting[0] = (what, time.monotonic() + seconds, test)
                return True
            except StopIteration:
                result[0] = None
            except Exception as error:  # noqa: BLE001
                result[0] = repr(error)
                # Not with shot(): what failed may have been a screenshot.
                subprocess.run(["grim", SHOTS / "failed.png"], check=False)
            window.close()
            return False

        GLib.timeout_add(300, tick)

    app.run_window(store, on_open)
    if result[0]:
        sys.exit(f"FAILED: {result[0]}")
    print("All of it works.")


if __name__ == "__main__":
    main()
