#!/usr/bin/env bash
# Export debug APK and install + launch it on the connected Android phone.
set -euo pipefail
cd "$(dirname "$0")"
APK=build/star-drifter-debug.apk
godot --headless --export-debug "Android" "$APK"
timeout 15 adb wait-for-device || { echo "Kein Handy per adb verbunden (USB-Debugging / adb pair)."; exit 1; }
adb install -r "$APK"
adb shell monkey -p org.driftkurier.prototype -c android.intent.category.LAUNCHER 1 >/dev/null
echo "Installiert und gestartet."
