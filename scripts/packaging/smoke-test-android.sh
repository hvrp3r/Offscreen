#!/usr/bin/env bash
# Installs the APK from dist/ on the running emulator and checks the app stays up.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
APP=org.offscreen.offscreen_mobile

adb install "$(ls "$ROOT"/dist/*.apk)"
adb shell am start -W -n "$APP/.MainActivity"
sleep 15
adb shell pidof "$APP"
