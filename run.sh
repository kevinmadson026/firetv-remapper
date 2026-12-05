#!/usr/bin/env bash
# Simple launcher: pushes the script, stops old instances, and starts a new one.
# IMPORTANT: change the IP below whenever the Fire TV address changes.
IP="192.168.1.20:5555"

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
LOCAL_SCRIPT="$SCRIPT_DIR/firetv-remapper.sh"
REMOTE_SCRIPT="/sdcard/firetv-remapper.sh"
REMOTE_LOG="/sdcard/firetv-remapper.log"

if ! command -v adb >/dev/null 2>&1; then
    echo "Error: adb was not found. Install Android Platform Tools and try again." >&2
    exit 1
fi
if [[ ! -f "$LOCAL_SCRIPT" ]]; then
    echo "Error: file not found: $LOCAL_SCRIPT" >&2
    exit 1
fi

printf 'ADB Device: %s\n' "$IP"
printf 'Pushing firetv-remapper.sh to %s...\n' "$REMOTE_SCRIPT"
adb connect "$IP"
adb -s "$IP" push "$LOCAL_SCRIPT" "$REMOTE_SCRIPT"

printf 'Stopping old instances of firetv-remapper.sh and getevent...\n'
adb -s "$IP" shell 'pkill -9 -f firetv-remapper.sh 2>/dev/null || true; pkill -9 -f getevent 2>/dev/null || true'

printf 'Starting remapper in the background; remote log: %s\n' "$REMOTE_LOG"
adb -s "$IP" shell "nohup sh $REMOTE_SCRIPT > $REMOTE_LOG 2>&1 &"
printf 'Command sent. To follow the log: adb -s %s shell tail -f %s\n' "$IP" "$REMOTE_LOG"
