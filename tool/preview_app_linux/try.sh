#!/usr/bin/env bash
# Runs try.py in a desktop without a screen: sway, which like Hyprland is a
# tiling Wayland desktop, but needs no graphics card.
# Usage: try.sh SHOTS [ARCHIVE]
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
mkdir -p "$1" "$work/home"
mkdir -m 700 "$work/run"
shots=$(realpath "$1")
archive=${2:+$(realpath "$2")}
cat > "$work/config" <<EOF
output HEADLESS-1 resolution 1600x900
exec "${PYTHON:-python3} $here/try.py $shots $archive > $work/out.txt 2>&1; echo \$? > $work/code; swaymsg exit"
EOF
env -u DISPLAY -u WAYLAND_DISPLAY HOME="$work/home" XDG_RUNTIME_DIR="$work/run" \
  XDG_DATA_HOME="$work/home/.local/share" XDG_CONFIG_HOME="$work/home/.config" \
  WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman LIBGL_ALWAYS_SOFTWARE=1 \
  GDK_BACKEND=wayland XDG_SESSION_TYPE=wayland NO_AT_BRIDGE=1 \
  timeout 420 dbus-run-session sway -c "$work/config" > "$work/sway.txt" 2>&1 || true
cat "$work/out.txt" || tail -n 40 "$work/sway.txt"
code=$(cat "$work/code" 2>/dev/null || echo 1)
rm -rf "$work"
exit "$code"
