#!/usr/bin/env python3
"""Tries the app on an emulator, with builds from the public page.

Installs the newest preview the way a person would, and opens it.
Usage: try.py APK FOLDER_FOR_SCREENSHOTS
"""

import base64
import io
import json
import os
import re
import subprocess
import sys
import time
import urllib.request
import xml.etree.ElementTree as ET

from PIL import Image

APP = "com.wornox.mangatan.builds"
PREVIEW = "com.wornox.mangatan.preview"
REAL = "com.wornox.mangatan"
LIST = "https://github.com/Wornox/Mangatan/releases/download/preview/builds.json"


def adb(*args, text=True):
    done = subprocess.run(["adb", *args], capture_output=True, text=text, timeout=300)
    return done.stdout


def shell(command):
    return adb("shell", command)


def shot(name):
    path = os.path.join(shots, f"{name}.png")
    with open(path, "wb") as f:
        f.write(adb("exec-out", "screencap", "-p", text=False))
    # Also in the log, for whoever can read that but not download the files.
    small = io.BytesIO()
    with Image.open(path) as image:
        image.convert("RGB").resize((360, 360 * image.height // image.width)).save(small, "JPEG", quality=60)
    print(f"::group::{name}.jpg\n{base64.b64encode(small.getvalue()).decode()}\n::endgroup::")
    print(f"[{name}] {' | '.join(t for t, _ in texts())}", flush=True)


def texts():
    """What the screen says, with the middle of each text."""
    shell("uiautomator dump /sdcard/ui.xml")
    try:
        nodes = ET.fromstring(shell("cat /sdcard/ui.xml")).iter("node")
    except ET.ParseError:
        return []
    found = []
    for node in nodes:
        text = node.get("text") or node.get("content-desc")
        if text:
            x1, y1, x2, y2 = map(int, re.findall(r"\d+", node.get("bounds")))
            found.append((text, ((x1 + x2) // 2, (y1 + y2) // 2)))
    return found


def wait(pattern, seconds=90):
    end = time.time() + seconds
    while time.time() < end:
        for text, place in texts():
            if re.search(pattern, text):
                return place
        time.sleep(1)
    shot("failed")
    print(adb("logcat", "-d", "-t", "300", "*:W"))
    raise SystemExit(f"Nothing on the screen says {pattern!r}")


def tap(pattern, seconds=90):
    x, y = wait(pattern, seconds)
    shell(f"input tap {x} {y}")


def main():
    print(adb("install", apk))
    # Sending the phone to the settings for this is Android's own screen.
    shell(f"appops set {APP} REQUEST_INSTALL_PACKAGES allow")
    shell(f"am start -W -n {APP}/.ListActivity")
    builds = builds_of("androidPreview")
    if not builds:
        wait("There are no Android previews yet")
        shot("empty")
        return
    newest = max(builds, key=lambda b: (b["build"], b["run"]))
    wait(f"^Build {newest['build']}$")
    shot("list")
    tap(f"^Build {newest['build']}$")
    wait("^Download and install")
    shot("build")
    tap("^Download and install")
    tap("(?i)^install$", 300)
    # The installer closes by itself or offers to open the app.
    end = time.time() + 180
    while PREVIEW not in shell("pm list packages") and time.time() < end:
        time.sleep(2)
    time.sleep(3)
    shot("installer")
    if any(re.search("(?i)^done$", t) for t, _ in texts()):
        tap("(?i)^done$")
    wait("This is the preview on the phone now")
    shot("installed")
    shell("logcat -c")
    tap("^Open$")
    opened = stays_open(PREVIEW, "preview")

    # The real app next to it, which also shows whether this emulator can run
    # an ARM build at all.
    real = max((b for b in builds_of("android")), key=lambda b: (b["build"], b["run"]))
    path = os.path.join(os.path.dirname(apk), "real.apk")
    urllib.request.urlretrieve(real["android"]["url"], path)
    print(adb("install", path))
    shell("logcat -c")
    shell(f"monkey -p {REAL} -c android.intent.category.LAUNCHER 1")
    real_opened = stays_open(REAL, "real")
    print(shell("pm list packages mangatan"))
    print(shell("ls -d /sdcard/Mangayomi /sdcard/MangatanPreview 2>&1"))
    if not opened and real_opened:
        raise SystemExit("The preview closed by itself, and the real app did not")
    if not opened:
        print("::warning::Neither app runs on this emulator, so the preview was only installed")


def builds_of(platform):
    with urllib.request.urlopen(LIST) as answer:
        return [b for b in json.load(answer)["builds"] if platform in b]


def stays_open(package, name):
    time.sleep(40)
    shot(name)
    if shell(f"pidof {package}").strip():
        return True
    print(f"{package} closed by itself")
    print(shell("logcat -d -b crash -t 120"))
    print(shell("logcat -d | grep -E 'ActivityTaskManager|ActivityManager' | grep mangatan | tail -20"))
    return False

apk, shots = sys.argv[1:]
os.makedirs(shots, exist_ok=True)
main()
