#!/usr/bin/env python3
"""Installs a build on this machine, walks through it and takes screenshots.

Usage: try.py android APK STEPS SHOTS
       try.py windows FOLDER STEPS SHOTS

STEPS is a text file with one step per line, see guides/cloud-testing.md.
Meant for the throwaway machines of GitHub Actions: on Windows it writes into
the profile of the user that runs it.
"""

import base64
import io
import os
import re
import shutil
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SAMPLE = os.path.join(HERE, "sample")


class Failed(Exception):
    pass


class Android:
    app = "com.wornox.mangatan.preview"
    folder = "/storage/emulated/0/MangatanPreview"

    def adb(self, *args, text=True):
        return subprocess.run(["adb", *args], capture_output=True, text=text, timeout=300).stdout

    def shell(self, command):
        return self.adb("shell", command)

    def start(self, apk):
        installed = subprocess.run(["adb", "install", "-r", apk], capture_output=True, text=True, timeout=600)
        print(installed.stdout, installed.stderr)
        if installed.returncode:
            raise Failed("The build does not install")
        # Android's own screens for these are not what is tried here.
        self.shell(f"appops set --uid {self.app} MANAGE_EXTERNAL_STORAGE allow")
        self.shell(f"pm grant {self.app} android.permission.POST_NOTIFICATIONS")
        self.shell(f"mkdir -p {self.folder}/local")
        self.adb("push", SAMPLE + "/.", f"{self.folder}/local/")
        # A slow machine makes Android's own home screen hang and say so on top.
        self.shell("settings put global hide_error_dialogs 1")
        for text, (x, y) in self.texts():
            if text == "Wait":
                self.tap(x, y)
        self.shell("logcat -c")
        self.open()

    def open(self):
        self.shell(f"monkey -p {self.app} -c android.intent.category.LAUNCHER 1")

    def restart(self):
        self.shell(f"am force-stop {self.app}")
        time.sleep(2)
        self.open()

    def running(self):
        return bool(self.shell(f"pidof {self.app}").strip())

    def texts(self):
        self.shell("rm -f /sdcard/ui.xml; uiautomator dump /sdcard/ui.xml")
        try:
            nodes = ET.fromstring(self.shell("cat /sdcard/ui.xml")).iter("node")
        except ET.ParseError:
            return []
        found = []
        for node in nodes:
            text = node.get("text") or node.get("content-desc") or node.get("hint")
            if node.get("class", "").endswith("EditText"):
                text = f"(field) {text or ''}"  # Not a result with the same name.
            if not text and node.get("clickable") == "true":
                text = "(button)"  # So that "shot" lists it.
            if text:
                x1, y1, x2, y2 = map(int, re.findall(r"-?\d+", node.get("bounds")))
                found.append((text, ((x1 + x2) // 2, (y1 + y2) // 2)))
        return found

    def picture(self):
        return Image.open(io.BytesIO(self.adb("exec-out", "screencap", "-p", text=False)))

    def size(self):
        return self.picture().size

    def tap(self, x, y):
        self.shell(f"input tap {x} {y}")

    def drag(self, x1, y1, x2, y2):
        self.shell(f"input swipe {x1} {y1} {x2} {y2} 300")

    def type(self, text):
        text = text.replace("'", "")
        for _ in range(3):
            self.shell("input text '%s'" % text.replace(" ", "%s"))
            time.sleep(1)
            fields = [found[8:] for found, _ in self.texts() if found.startswith("(field) ")]
            if not fields or text in fields:
                return
            # A field that has just been tapped can miss the first letter.
            print(f"(the field says {fields}, typing again)")
            self.shell("input keyevent KEYCODE_MOVE_END; input keyevent " + "KEYCODE_DEL " * 60)

    def back(self):
        self.shell("input keyevent BACK")

    def enter(self):
        self.shell("input keyevent ENTER")

    def app_log(self):
        """Needs "Save logs across restarts" under More > About."""
        return self.shell(f"cat {self.folder}/logs.txt || ls -la {self.folder} 2>&1")

    def record(self, on):
        """Records which sites are asked and when, not what is sent."""
        if on:
            self.adb("root")
            self.adb("wait-for-device")
            self.capture = subprocess.Popen(
                ["adb", "shell", "tcpdump -i any -U -s 2000 -w /data/local/tmp/net.pcap 'port 443 or port 53'"],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            )
            return
        self.shell("pkill -INT tcpdump")
        self.capture.wait(20)
        self.adb("pull", "/data/local/tmp/net.pcap", "net.pcap")
        import network

        print(network.table("net.pcap"), flush=True)

    def log(self):
        crash = self.shell("logcat -d -b crash -t 150")
        return crash + self.shell("logcat -d -t 1500 | grep -E 'flutter|mangatan|DEBUG|FATAL|ActivityManager' | tail -80")


class Windows:
    def start(self, folder):
        from pywinauto import Desktop, keyboard, mouse

        self.desktop, self.keyboard, self.mouse = Desktop, keyboard, mouse
        if not os.path.exists(os.path.join(folder, "own-profile.txt")):
            raise Failed("This is not a test build: own-profile.txt is missing")
        local = os.path.join(
            os.environ["LOCALAPPDATA"], "MangatanPreview", "profile", "library-0", "documents", "Mangatan", "local"
        )
        shutil.copytree(SAMPLE, local, dirs_exist_ok=True)
        self.process = subprocess.Popen([os.path.join(folder, "mangayomi.exe")], cwd=folder)
        end = time.time() + 120
        while time.time() < end:
            found = Desktop(backend="uia").windows(process=self.process.pid, visible_only=True)
            if found:
                self.window = found[0]
                time.sleep(3)
                self.window.maximize()
                return
            time.sleep(1)
        raise Failed("The window did not open")

    def running(self):
        return self.process.poll() is None

    def texts(self):
        found = []
        try:
            for item in self.window.descendants():
                text = item.element_info.name
                if text:
                    middle = item.rectangle().mid_point()
                    found.append((text, (middle.x, middle.y)))
        except Exception as error:  # The screen changed while it was read.
            print(f"(reading the screen: {error})")
        return found

    def picture(self):
        from PIL import ImageGrab

        return ImageGrab.grab()

    def size(self):
        return self.picture().size

    def tap(self, x, y):
        self.mouse.click(coords=(x, y))

    def drag(self, x1, y1, x2, y2):
        self.mouse.scroll(coords=(x1, y1), wheel_dist=-5 if y2 < y1 else 5)

    def type(self, text):
        self.keyboard.send_keys(re.sub(r"([+^%~(){}\[\]])", r"{\1}", text), with_spaces=True)

    def back(self):
        self.keyboard.send_keys("{ESC}")

    def enter(self):
        self.keyboard.send_keys("{ENTER}")

    def log(self):
        return subprocess.run(
            ["powershell", "-Command", "Get-WinEvent -FilterHashtable @{LogName='Application';Level=2} -MaxEvents 5 "
             "-ErrorAction Ignore | Format-List TimeCreated,Message"],
            capture_output=True, text=True,
        ).stdout


class Walk:
    def __init__(self, device, shots):
        self.device, self.shots, self.count = device, shots, 0

    def find(self, pattern, texts=None):
        """The middle of the first text that is [pattern], or has it as a line.

        A text of several lines is also seen as one, joined with " / ".
        """
        for text, place in texts or self.device.texts():
            lines = [line.strip() for line in text.splitlines()]
            if any(re.fullmatch(pattern, line, re.I) for line in [" / ".join(lines), *lines]):
                return place
        return None

    def wait(self, pattern, seconds):
        end = time.time() + seconds
        while True:
            place = self.find(pattern)
            if place:
                return place
            if not self.device.running():
                raise Failed("The app closed by itself")
            if time.time() > end:
                raise Failed(f"Nothing on the screen says {pattern!r}")
            time.sleep(1)

    def scroll(self, up=False):
        width, height = self.device.size()
        low, high = int(height * 0.7), int(height * 0.35)
        start, end = (high, low) if up else (low, high)
        self.device.drag(width // 2, start, width // 2, end)

    def scroll_to(self, pattern):
        """Looks further down, and from the bottom on back up."""
        before, up = None, False
        for _ in range(150):
            texts = self.device.texts()
            place = self.find(pattern, texts)
            # Not behind the bar at the bottom.
            if place and place[1] < self.device.size()[1] * 0.88:
                return place
            if texts == before:
                if up:
                    break
                up = True
            before = texts
            self.scroll(up)
            time.sleep(0.7)
        raise Failed(f"Scrolled through without finding {pattern!r}")

    def shot(self, name, words=True):
        self.count += 1
        name = f"{self.count:02}-{re.sub(r'[^A-Za-z0-9-]+', '-', name)}"
        picture = self.device.picture().convert("RGB")
        picture.save(os.path.join(self.shots, f"{name}.png"))
        # Also in the log, for whoever can read that but not download files.
        picture.thumbnail((1280, 1280))
        small = io.BytesIO()
        picture.save(small, "JPEG", quality=75)
        print(f"::group::{name}.jpg\n{base64.b64encode(small.getvalue()).decode()}\n::endgroup::")
        if not words:
            return
        words = " | ".join(
            t.replace("\n", " / ") if t != "(button)" else f"(button {x},{y})" for t, (x, y) in self.device.texts()
        )
        print(f"[{name}] {words}", flush=True)

    def follow(self, path):
        with open(path, encoding="utf-8") as f:
            lines = [line.strip() for line in f]
        for line in lines:
            if line.startswith("include "):
                self.follow(os.path.join(os.path.dirname(path), line.split()[1] + ".txt"))
            elif line and not line.startswith("#"):
                print(f"> {line}", flush=True)
                self.step(line)

    def step(self, line):
        verb, _, rest = line.partition(" ")
        rest = rest.strip()
        if verb == "tap":
            place = self.wait(rest, 60)
            print(f"(at {place})")
            self.device.tap(*place)
        elif verb == "tap?":
            place = self.find(rest)
            if place:
                self.device.tap(*place)
        elif verb == "wait":
            self.wait(rest, 120)
        elif verb == "shot":
            self.shot(rest)
        elif verb == "tapat":
            across, down = (float(n) / 100 for n in rest.split())
            width, height = self.device.size()
            self.device.tap(int(width * across), int(height * down))
        elif verb == "wheel":
            across, down, turns = (float(n) for n in rest.split())
            width, height = self.device.size()
            place = (int(width * across / 100), int(height * down / 100))
            self.device.mouse.move(coords=(place[0] - 9, place[1] - 9))
            time.sleep(0.3)
            self.device.mouse.move(coords=place)
            time.sleep(0.3)
            for _ in range(int(abs(turns))):
                self.device.mouse.scroll(coords=place, wheel_dist=-1 if turns > 0 else 1)
                time.sleep(0.05)
        elif verb == "scroll":
            self.scroll(up=rest == "up")
        elif verb == "install":
            # The button of the row with this name.
            _, y = self.scroll_to(rest)
            buttons = [place for text, place in self.device.texts() if text == "Install"]
            button = min(buttons, key=lambda place: abs(place[1] - y), default=None)
            if not button or abs(button[1] - y) > 120:
                raise Failed(f"{rest!r} has no Install button")
            self.device.tap(*button)
        elif verb == "readall":
            before = None
            for _ in range(40):
                texts = self.device.texts()
                if texts == before:
                    break
                before = texts
                self.shot(rest)
                self.scroll()
                self.scroll()
                time.sleep(1)
        elif verb == "scrollto":
            self.scroll_to(rest)
        elif verb == "film":
            seconds, _, name = rest.partition(" ")
            start = time.time()
            while time.time() - start < float(seconds):
                self.shot(f"{name}-{time.time() - start:.0f}s", words=False)
                time.sleep(1)
        elif verb == "network":
            self.device.record(rest == "start")
        elif verb == "type":
            self.device.type(rest)
        elif verb == "enter":
            self.device.enter()
        elif verb == "swipe":
            width, height = self.device.size()
            right, left = int(width * 0.85), int(width * 0.15)
            start, end = (right, left) if rest == "left" else (left, right)
            self.device.drag(start, height * 3 // 4, end, height * 3 // 4)
        elif verb == "restart":
            self.device.restart()
        elif verb == "applog":
            lines = [line for line in self.device.app_log().splitlines() if re.search(rest, line)]
            whole = self.device.app_log().count("\n")
            print("\n".join([f"The app's log, {len(lines)} of {whole} lines:", *lines[-200:]]))
        elif verb == "back":
            self.device.back()
        elif verb == "pause":
            time.sleep(float(rest))
        else:
            raise Failed(f"Unknown step {line!r}")
        time.sleep(1)


def main():
    platform, build, steps, shots = sys.argv[1:]
    os.makedirs(shots, exist_ok=True)
    device = {"android": Android, "windows": Windows}[platform]()
    walk = Walk(device, shots)
    try:
        device.start(build)
        walk.follow(steps)
        if not device.running():
            raise Failed("The app closed by itself")
    except Failed as error:
        walk.shot("failed")
        print(device.log())
        raise SystemExit(f"::error::{error}")
    print("Every step worked")


if __name__ == "__main__":
    main()
