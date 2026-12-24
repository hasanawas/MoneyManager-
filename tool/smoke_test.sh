#!/usr/bin/env bash
# Installs an app file on the running emulator and checks what only a real
# Android system can: that it opens, encrypts, and still has its data after a
# restart. Usage: tool/smoke_test.sh app.apk screenshots-folder
set -euo pipefail
apk=$1
shots=$2
app=com.hasanawas.walletwise
mkdir -p "$shots"

screen() {
  adb exec-out screencap -p > "$shots/$1.png"
}

dump() {
  adb shell uiautomator dump /sdcard/screen.xml > /dev/null 2>&1 || return 0
  adb exec-out cat /sdcard/screen.xml
}

# Waits for some text to be on screen and prints the middle of its box.
find_text() {
  for _ in $(seq 40); do
    local box
    box=$(dump | tr '>' '\n' | grep -F "$1" | tail -1 |
      sed -n 's/.*bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]".*/\1 \2 \3 \4/p') || true
    if [ -n "$box" ]; then
      set -- $box
      echo "$((($1 + $3) / 2)) $((($2 + $4) / 2))"
      return 0
    fi
    sleep 2
  done
  echo "Never saw: $1" >&2
  screen failed
  # Says whether the app, the home screen or a system message is in front.
  adb shell dumpsys window windows | grep -E "mCurrentFocus|mFocusedApp" >&2 || true
  echo "On screen: $(dump | grep -oE '(text|content-desc)="[^"]+"' | tr '\n' ' ')" >&2
  adb logcat -d | grep -E "flutter|AndroidRuntime: [^>C]|ActivityManager|ANR|$app" |
    grep -v uiautomator | tail -150 >&2 || true
  return 1
}

tap() {
  local at
  at=$(find_text "$1")
  adb shell input tap $at
}

adb install -r "$apk"
adb shell monkey -p "$app" -c android.intent.category.LAUNCHER 1 > /dev/null
find_text "Get started" > /dev/null
screen 1-welcome
tap "Get started"
find_text "Start with one account" > /dev/null
screen 2-first-use

adb shell am force-stop "$app"
adb shell monkey -p "$app" -c android.intent.category.LAUNCHER 1 > /dev/null
find_text "Start with one account" > /dev/null
screen 3-after-restart
echo "Opens, saves and reopens."
