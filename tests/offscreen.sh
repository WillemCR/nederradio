#!/bin/bash
# offscreen.sh <test.qml>: runs a test on the real widget with the installed
# Omarchy components. Offscreen: no Wayland, no X, no D-Bus and private state and
# runtime directories, so nothing shows or sounds on the desktop. Only
# Ui.KeyboardPanel is replaced, by KeyboardPanelStub.qml.
#   NEDERRADIO_SHOTS=<dir>   also save a picture of every state there
#   NEDERRADIO_THEME=<dir>   draw with this theme (default: tokyo-night)
#   NEDERRADIO_LANGUAGE=nl   language of the texts (default: en)

set -euo pipefail

here=$(realpath "$(dirname "$0")")
omarchy=${OMARCHY_PATH:-/usr/share/omarchy}
theme=${NEDERRADIO_THEME:-$omarchy/themes/tokyo-night}

work=$(mktemp -d /tmp/nederradio-test.XXXXXX) # short: a socket path has a limit of 108 bytes
state=$work/home/.local/state

cleanup() {
  XDG_STATE_HOME=$state XDG_RUNTIME_DIR=$work/run "$here/../bin/nederradio" stop
  rm -rf "$work"
}
trap cleanup EXIT

# The user's own settings, for the fonts, but with the music folder in $HOME.
mkdir "$work/settings"
ln -s "${XDG_CONFIG_HOME:-$HOME/.config}"/* "$work/settings/"
rm -f "$work/settings/user-dirs.dirs"
echo 'XDG_MUSIC_DIR="$HOME/Music"' >"$work/settings/user-dirs.dirs"

mkdir -p "$work"/{config,run} "$state/omarchy/current/theme"
cp "$theme"/*.toml "$state/omarchy/current/theme/"
ln -s "$omarchy/shell/Commons" "$omarchy/shell/services" "$work/config/"
cp -r "$omarchy/shell/Ui" "$work/config/Ui"
cp "$here/KeyboardPanelStub.qml" "$work/config/Ui/KeyboardPanel.qml"
cp "$here/Harness.qml" "$work/config/"
cp "$here/$1" "$work/config/shell.qml"
echo "${NEDERRADIO_LANGUAGE:-en}" >"$work/language"
: >"$work/calls"

env -u WAYLAND_DISPLAY -u DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE \
  HOME="$work/home" XDG_CONFIG_HOME="$work/settings" XDG_STATE_HOME="$state" \
  XDG_RUNTIME_DIR="$work/run" DBUS_SESSION_BUS_ADDRESS="unix:path=$work/no-bus" OMARCHY_LANGUAGE_FILE="$work/language" \
  QT_QPA_PLATFORM=offscreen QT_QPA_PLATFORMTHEME=generic QSG_RHI_BACKEND=software \
  NEDERRADIO_MPV_OPTS=--ao=null NEDERRADIO_MPRIS=/none \
  NEDERRADIO_TEST_DIR="$here" NEDERRADIO_TEST_LOG="$work/calls" NEDERRADIO_SHOTS="${NEDERRADIO_SHOTS:-}" \
  timeout 90 qs -p "$work/config/shell.qml" --no-color >"$work/log" 2>&1 || true

if ! grep -q WIDGET_CHECK_PASSED "$work/log" ||
  grep -E '(nederradio/|config/(shell|Harness)\.qml).*(Error|Unable|Cannot|Binding loop)' "$work/log"; then
  cat "$work/log"
  echo "$1: FAILED"
  exit 1
fi
echo "$1: passed"
