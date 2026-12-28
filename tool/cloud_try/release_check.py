#!/usr/bin/env python3
"""Checks where a real Windows release keeps its library.

Usage: release_check.py NEW_FOLDER OLD_FOLDER SHOTS
Only for a throwaway machine: it deletes the libraries in the user's folder.
"""

import json
import os
import shutil
import subprocess
import sys
import time
import traceback

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib.util

spec = importlib.util.spec_from_file_location(
    "walk", os.path.join(os.path.dirname(os.path.abspath(__file__)), "try.py"))
walk_module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(walk_module)

HOME = os.environ["USERPROFILE"]
DATA = os.path.join(HOME, "MangatanSync-data")
DOCS = os.path.join(HOME, "Documents")
SUPPORT = os.path.join(os.environ["APPDATA"], "kodjodevf")
DB = os.path.join("databases", "mangayomiDb.isar")


class Release(walk_module.Windows):
    def pids(self):
        out = subprocess.run(["tasklist", "/FI", "IMAGENAME eq mangayomi.exe", "/FO", "CSV", "/NH"],
                             capture_output=True, text=True).stdout
        return [int(line.split('","')[1]) for line in out.splitlines() if line.startswith('"')]

    def start(self, folder, env=None):
        from pywinauto import Desktop, keyboard, mouse

        self.desktop, self.keyboard, self.mouse = Desktop, keyboard, mouse
        assert not os.path.exists(os.path.join(folder, "own-profile.txt")), "This is a preview"
        subprocess.Popen([os.path.join(folder, "mangayomi.exe")], cwd=folder, env={**os.environ, **(env or {})})
        self.attach()

    def attach(self, but=()):
        end = time.time() + 120
        while time.time() < end:
            for pid in self.pids():
                if pid in but:
                    continue
                found = self.desktop(backend="uia").windows(process=pid, visible_only=True)
                if found:
                    self.window = found[0]
                    time.sleep(4)
                    self.window.maximize()
                    time.sleep(2)
                    return
            time.sleep(1)
        raise walk_module.Failed("The window did not open")

    def running(self):
        return bool(self.pids())

    def close(self):
        subprocess.run(["taskkill", "/IM", "mangayomi.exe"], capture_output=True)
        end = time.time() + 20
        while self.pids() and time.time() < end:
            time.sleep(1)
        print("extension server after closing:", [line[:140] for line in java()], flush=True)
        print("app closed by itself" if not self.pids() else "NOTE app had to be forced to close", flush=True)
        subprocess.run(["taskkill", "/F", "/IM", "mangayomi.exe"], capture_output=True)
        time.sleep(2)


def java():
    out = subprocess.run(["powershell", "-NoProfile", "-Command",
                          "Get-CimInstance Win32_Process -Filter \"Name='java.exe' or Name='javaw.exe'\""
                          " | ForEach-Object { \"$($_.ProcessId) $($_.CommandLine)\" }"],
                         capture_output=True, text=True).stdout
    return [line.strip()[:300] for line in out.splitlines() if line.strip()]


def clean():
    # The runner is thrown away, and only the app starts Java on it.
    left = java()
    if left:
        print("NOTE extension server still running after the app closed:", left, flush=True)
        for name in ("java.exe", "javaw.exe"):
            subprocess.run(["taskkill", "/F", "/IM", name], capture_output=True)
        time.sleep(3)
    for path in (DATA, os.path.join(DOCS, "Mangatan"), os.path.join(DOCS, "Mangayomi"), SUPPORT, r"C:\chosen"):
        shutil.rmtree(path, ignore_errors=True)
        assert not os.path.exists(path), path


def check(what, right):
    print(f"{'OK  ' if right else 'BAD '} {what}", flush=True)
    if not right:
        raise walk_module.Failed(what)


def has(folder):
    return os.path.exists(os.path.join(folder, DB))


def main(new, old, shots):
    os.makedirs(shots, exist_ok=True)
    device = Release()
    walk = walk_module.Walk(device, shots)

    def opened():
        end = time.time() + 60
        while time.time() < end:
            if walk.find("Skip for now") or walk.find("Next"):
                return False
            if walk.find("Library.*"):
                return True
            time.sleep(1)
        return False

    def finish_welcome():
        walk.wait("Next", 120)
        walk.step("tap Next")
        time.sleep(2)
        walk.step("tap? Next")
        time.sleep(1)
        walk.step("tap Skip for now")
        time.sleep(4)

    def fresh():
        device.start(new)
        walk.wait("Next", 120)
        walk.shot("new-welcome")
        check("a new library is made in MangatanSync-data", has(DATA))
        check("and none in Documents", not has(os.path.join(DOCS, "Mangatan")))
        walk.step("tap Choose folders")
        time.sleep(2)
        walk.shot("new-folders")
        check("the page shows that folder", any("MangatanSync-data" in t for t, _ in device.texts()))
        walk.step("tap Done")
        time.sleep(1)
        finish_welcome()
        walk.step("tap More / Tab.*")
        time.sleep(2)
        walk.step("scrollto About")
        walk.step("tap About")
        time.sleep(3)
        walk.shot("new-about")
        check("About names both versions", any("Mangatan 1.3.6" in t and "1.0.1" in t for t, _ in device.texts()))

    def update():
        device.start(old)
        finish_welcome()
        device.close()
        made = next(n for n in ("Mangatan", "Mangayomi") if has(os.path.join(DOCS, n)))
        print("1.0.0 made its library in Documents\\" + made)
        device.start(new)
        time.sleep(5)
        walk.shot("update-library")
        check("the library of 1.0.0 opens, without the welcome screen", walk.find("Library.*") and not walk.find("Skip for now"))
        check("no second library is made", not has(DATA))

    def redirected():
        env = {"USERPROFILE": DATA, "APPDATA": os.path.join(DATA, "AppData", "Roaming"),
               "LOCALAPPDATA": os.path.join(DATA, "AppData", "Local")}
        for folder in (*env.values(), os.path.join(DATA, "Documents")):
            os.makedirs(folder, exist_ok=True)
        device.start(old, env)
        finish_welcome()
        device.close()
        made = [n for n in ("Mangatan", "Mangayomi") if has(os.path.join(DATA, "Documents", n))]
        print("1.0.0 with a redirected user folder made its library in", made)
        check("1.0.0 used the redirected folder", made)
        device.start(new, env)
        time.sleep(5)
        walk.shot("redirected-library")
        check("the redirected library opens, without the welcome screen",
              opened())
        check("no second library is made", not has(DATA) and not has(os.path.join(DOCS, "Mangatan")))
        device.close()
        device.start(new)
        time.sleep(5)
        walk.shot("redirected-library-started-directly")
        check("started without the redirection, the same library opens",
              opened() and not has(DATA))

    def restart():
        os.makedirs(r"C:\chosen")
        support = os.path.join(SUPPORT, "Mangatan")
        os.makedirs(support)
        with open(os.path.join(support, "folders.json"), "w") as f:
            json.dump({"data": r"C:\chosen"}, f)
        device.start(new)
        walk.wait("Next", 120)
        check("a chosen folder is used", has(r"C:\chosen") and not has(DATA))
        walk.step("tap Choose folders")
        time.sleep(2)
        before = device.pids()
        walk.step("tap Use the default folder")
        time.sleep(2)
        walk.shot("restart-question")
        walk.step("tap Restart now")
        time.sleep(3)
        device.attach(but=before)
        time.sleep(4)
        walk.shot("restarted")
        check("the app started again with the default folder", has(DATA) and not set(before) & set(device.pids()))
        check("the old library is still there", has(r"C:\chosen"))

    bad = 0
    for part in (fresh, update, redirected, restart):
        print(f"=== {part.__name__}", flush=True)
        clean()
        try:
            part()
        except Exception:
            bad += 1
            traceback.print_exc()
            try:
                walk.shot(f"failed-{part.__name__}")
            except Exception as error:
                print(error)
            print(device.log())
        device.close()
    print(f"RESULT: {bad} of 4 parts failed")
    sys.exit(bool(bad))


main(*sys.argv[1:])
