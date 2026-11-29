#!/bin/bash
# Install the Aerial (video) lock screen patch.
# Supported lock screen files:
#   - the pearOS NiceC0re / Plasma 6.7 style file (matched by BASE.sha256)
#   - a Plasma 6.8 style file (matched by anchors, see patch-plasma68.py)
# If neither matches, nothing is changed.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
DIR="${LOCKSCREEN_DIR:-/usr/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen}"
TARGET="$DIR/LockScreenUi.qml"

if [ "$(id -u)" = 0 ]; then
  echo "Run this as your normal user (it asks for sudo only when needed)."
  exit 1
fi

install_watcher() {
  [ -z "$LOCKSCREEN_DIR" ] || return 0
  mkdir -p "$HOME/.local/bin" "$HOME/.config/systemd/user"
  install -m 755 "$HERE/aerial-lockframe-watcher.sh" "$HOME/.local/bin/"
  install -m 644 "$HERE/aerial-lockframe-watcher.service" "$HOME/.config/systemd/user/"
  systemctl --user daemon-reload
  if pgrep -f lock-chime-watcher.py >/dev/null 2>&1 && grep -q lockframe "$HOME/lock-chime-watcher.py" 2>/dev/null; then
    echo "A lock chime watcher is running and already hands over the frame."
    echo "The frame watcher was installed but not enabled."
  else
    systemctl --user enable --now aerial-lockframe-watcher.service
    echo "Frame watcher enabled (keeps the frozen lock screen frame after unlock)."
  fi
}

[ -f "$TARGET" ] || { echo "Not found: $TARGET"; exit 1; }

if grep -q "aerialPlayer" "$TARGET"; then
  echo "Aerial is already installed in $TARGET"
  install_watcher
  exit 0
fi

want="$(cat "$HERE/BASE.sha256")"
have="$(sha256sum "$TARGET" | cut -d' ' -f1)"
TMPD="$(mktemp -d)"

if [ "$want" = "$have" ]; then
  command -v patch >/dev/null || { rm -rf "$TMPD"; echo "patch is required: sudo pacman -S patch"; exit 1; }
  echo "Lock screen file matches the pearOS / Plasma 6.7 style. Using the classic patch."
  if ! sed "s#@HOME@#$HOME#g" "$HERE/LockScreenUi.qml.patch" | patch -s -o "$TMPD/new.qml" "$TARGET"; then
    rm -rf "$TMPD"
    echo "The patch did not apply. Nothing was changed."
    exit 1
  fi
elif command -v python3 >/dev/null && python3 "$HERE/patch-plasma68.py" "$TARGET" "$TMPD/new.qml" "$HOME" >/dev/null 2>&1; then
  echo "Lock screen file looks like the Plasma 6.8 style. Using the 6.8 patch."
else
  rm -rf "$TMPD"
  echo "Your lock screen file is not one this patch was made for."
  echo "Aerial was NOT installed (nothing was changed)."
  echo "  expected (classic): $want"
  echo "  found:              $have"
  echo "Please report your Plasma version: pacman -Q plasma-desktop"
  exit 1
fi

SUDO=""
[ -w "$DIR" ] || SUDO="sudo"
BAK="$TARGET.pre-aerial"
[ -e "$BAK" ] && BAK="$TARGET.pre-aerial-$(date +%Y%m%d-%H%M%S)"
$SUDO cp -p "$TARGET" "$BAK"
$SUDO install -m 644 "$TMPD/new.qml" "$TARGET"
rm -rf "$TMPD"

mkdir -p "$HOME/.cache/aerial" "$HOME/Videos/aerial"
echo "Aerial installed. Backup: $BAK"
install_watcher
echo "Put videos in ~/Videos/aerial and choose one in TimeWall. Lock the screen to test."
echo "After a plasma-desktop update, run this script again."
