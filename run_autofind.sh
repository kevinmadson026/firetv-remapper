#!/usr/bin/env bash
# Launcher with automatic Fire TV discovery on the local network.

PORT="5555"
# Initial default IP (in case you want to try directly before scanning, or leave empty)
DEFAULT_IP="192.168.1.20"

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

if ! command -v nc >/dev/null 2>&1; then
    echo "Error: the 'nc' (netcat) command is required for automatic scanning. Install it (e.g., sudo apt install netcat)." >&2
    exit 1
fi

# Tries to automatically detect the current subnet (e.g., 192.168.1)
get_subnet() {
    local subnet=""
    # Tries to get it via ip route or ifconfig
    if command -v ip >/dev/null 2>&1; then
        subnet=$(ip route | grep -oP 'src \K[0-9]+\.[0-9]+\.[0-9]+' | head -n1)
    fi
    if [[ -z "$subnet" ]] && command -v hostname >/dev/null 2>&1; then
        local local_ip
        local_ip=$(hostname -I 2>/dev/null | awk '{print $1}')
        if [[ -n "$local_ip" ]]; then
            subnet=$(echo "$local_ip" | awk -F. '{print $1"."$2"."$3}')
        fi
    fi
    # Fallback if it cannot be detected
    if [[ -z "$subnet" ]]; then
        subnet="192.168.1"
    fi
    echo "$subnet"
}

discover_firetv() {
    local subnet
    subnet=$(get_subnet)
    echo "Searching for Fire TV on network ${subnet}.0/24 (port ${PORT})..." >&2

    local found=""
    for i in $(seq 1 254); do
        local ip="${subnet}.${i}"
        if nc -z -w 1 "$ip" "$PORT" 2>/dev/null; then
            found="$ip"
            break
        fi
    done

    if [ -n "$found" ]; then
        echo "Fire TV found: ${found}" >&2
        echo "${found}:${PORT}"
        return 0
    else
        echo "No device with port ${PORT} found on network ${subnet}.0/24" >&2
        return 1
    fi
}

# Sets the IP: Tries the configured default or scans the network
IP=""
if [[ -n "${DEFAULT_IP}" ]] && nc -z -w 1 "${DEFAULT_IP}" "${PORT}" 2>/dev/null; then
    IP="${DEFAULT_IP}:${PORT}"
    printf 'Fire TV connected via default IP: %s\n' "$IP"
else
    printf 'Default IP did not respond. Starting automatic scan...\n'
    IP=$(discover_firetv || true)
    if [[ -z "$IP" ]]; then
        echo "Error: Could not automatically locate Fire TV on the network." >&2
        exit 1
    fi
fi

printf 'ADB Device: %s\n' "$IP"
printf 'Sending firetv-remapper.sh to %s...\n' "$REMOTE_SCRIPT"
adb connect "$IP"
adb -s "$IP" push "$LOCAL_SCRIPT" "$REMOTE_SCRIPT"

printf 'Stopping old instances of firetv-remapper.sh and getevent...\n'
adb -s "$IP" shell 'pkill -9 -f firetv-remapper.sh 2>/dev/null || true; pkill -9 -f getevent 2>/dev/null || true'

printf 'Starting remapper in the background; remote log: %s\n' "$REMOTE_LOG"
adb -s "$IP" shell "nohup sh $REMOTE_SCRIPT > $REMOTE_LOG 2>&1 &"
printf 'Command sent. To follow the log: adb -s %s shell tail -f %s\n' "$IP" "$REMOTE_LOG"
