#!/system/bin/sh
# Fire TV Remote Button Remapper - supervised edition
# Keep this file at /sdcard/firetv-remapper.sh
#
#   sh /sdcard/firetv-remapper.sh          start (detaches; replaces a running copy)
#   sh /sdcard/firetv-remapper.sh stop     stop
#   sh /sdcard/firetv-remapper.sh status   show state
#
# One press of an app button: opens APP0X_PACKAGE.
# Two quick presses: opens APP0X_PACKAGE_DOUBLE.
# Live TV button: one press opens LIVETV_TARGET (recent apps) INSTANTLY,
# two quick presses open LIVETV_DOUBLE (Appstore) and the cleanup
# (recents + other apps) runs in the background.
#
# Live TV fixes in this version:
#  - LIVETV_FALLBACK=1: if the Live TV guide shows up without the script
#    having seen the press, it is redirected to the recents screen.
#  - guard_livetv checks much sooner (0.3s steps at the start).
#  - on_screen only runs the heavy dumpsys if the process exists.
#  - the Live TV app is force-stopped a second time ~0.7s after the press,
#    to catch a guide that the system opens a moment late.
#  - the fallback never runs while the Appstore is being kept open.

BASE_DIR="/sdcard"
TMP_DIR="/data/local/tmp"
SCRIPT_PATH="$BASE_DIR/firetv-remapper.sh"
SUP_PID_FILE="$BASE_DIR/firetv-remapper.supervisor.pid"
PID_FILE="$BASE_DIR/firetv-remapper.pid"
LISTENER_PID_FILE="$BASE_DIR/firetv-remapper.listener.pid"
HEARTBEAT_FILE="$BASE_DIR/firetv-remapper.heartbeat"
ALIVE_FILE="$BASE_DIR/firetv-remapper.alive"
STATE_FILE="$BASE_DIR/firetv-remapper.state"
LOCK_FILE="$BASE_DIR/firetv-remapper.lock"
DEVICE_PATH_FILE="$BASE_DIR/firetv-remapper.device"
DEVICES_FILE="$BASE_DIR/firetv-remapper.devices"
BT_RETRY_FILE="$BASE_DIR/firetv-remapper.btretry"
LOG_FILE="$BASE_DIR/firetv-remapper.log"
PRESS_FILE="$BASE_DIR/firetv-remapper.press"
# While this file exists, the Appstore (venezia) is never closed.
KEEP_VENEZIA_FILE="$BASE_DIR/firetv-remapper.keepvenezia"
EVENTS="$TMP_DIR/firetv-remapper.events"
EVENTS_CUR="$TMP_DIR/firetv-remapper.events.cur"
LOG_TAG="firetv-remapper"
REMOTE_NAME="Amazon Fire TV Remote"

# my personal config
#APP01_PACKAGE="org.smarttube.stable"          # Prime Video
#APP02_PACKAGE="com.colinet.boxv3"             # Netflix
#APP03_PACKAGE="com.instantbits.cast.receiver" # Disney+
#APP04_PACKAGE="de.belu.appstarter"            # Hulu

#single press
APP01_PACKAGE="com.google.android.youtube.tv" # Prime Video
APP02_PACKAGE="org.xbmc.kodi"                 # Netflix
APP03_PACKAGE="org.videolan.vlc"              # Disney+
APP04_PACKAGE="com.esaba.downloader"           # Hulu

# my personal config
#APP01_PACKAGE_DOUBLE="com.amazon.firetv.youtube" # Prime Video
#APP02_PACKAGE_DOUBLE="com.global.unitviptv"             # Netflix
#APP03_PACKAGE_DOUBLE="com.lonelycatgames.Xplore"          # Disney+
#APP04_PACKAGE_DOUBLE="android.settings.SETTINGS"       # Hulu
#LIVETV_DOUBLE="com.amazon.venezia/com.amazon.venezia.ade.ADEHomeActivity" # Live TV (Appstore)

#double press
APP01_PACKAGE_DOUBLE="com.amazon.cloud9" # Prime Video
APP02_PACKAGE_DOUBLE="com.amazon.bueller.photos"             # Netflix
APP03_PACKAGE_DOUBLE="com.spotify.tv.android"          # Disney+
APP04_PACKAGE_DOUBLE="android.settings.SETTINGS"       # Hulu
LIVETV_DOUBLE="com.amazon.venezia/com.amazon.venezia.ade.ADEHomeActivity" # Live TV (Appstore)

PRIME_PACKAGE="com.amazon.firebat"
NETFLIX_PACKAGE="com.netflix.ninja"
HULU_PACKAGE="com.hulu.plus"
DISNEY_PACKAGE="com.disney.disneyplus"

LIVETV_PACKAGE="com.amazon.tv.livetv"
LIVETV_TARGET="com.amazon.tv.launcher/.deeplink.activity.RecentDeepLinkActivityDI"

# Process that hosts the recents screen, force-stopped when the Appstore opens
# (empty = skip). Do NOT put com.amazon.tv.launcher here unless you tested it:
# it would restart the whole home screen. To find it, open recents and run:
#   dumpsys activity activities | grep -iE 'recent|resumed'
RECENTS_PKG=""

TARGET_EVENT_PRIMEVIDEO="02e9"
TARGET_EVENT_NETFLIX="02e8"
TARGET_EVENT_DISNEY="02ea"
TARGET_EVENT_HULU="02eb"

DOUBLE_CS=80        # max time between the two presses (hundredths of a second)
CMD_TIMEOUT=15      # max seconds for any system command
STALE_LIMIT=60      # supervisor kills a worker silent for this long
CHECK_EVERY=5       # power/device health check interval
IDLE_REFRESH=600    # reopen an idle listener
BT_MISSING=86400    # remote missing this long (awake) before BT restart
BT_COOLDOWN=600     # minimum time between BT restarts
LIVETV_FALLBACK=0   # 1 = redirect Live TV whenever it is on screen, even if the press was missed
LIVETV_FIX_GAP=2    # minimum seconds between fallback redirects
LIVETV_RECHECK=0.7  # seconds before the second force-stop of Live TV after a press
MAX_LOG_BYTES=200000
DEBUG=0             # 1 = log every raw event (slower)

HAS_TIMEOUT=0
timeout -s KILL 2 true >/dev/null 2>&1 && HAS_TIMEOUT=1

log() {
    SIZE=$(wc -c < "$LOG_FILE" 2>/dev/null)
    if [ "${SIZE:-0}" -gt "$MAX_LOG_BYTES" ]; then
        cp "$LOG_FILE" "$LOG_FILE.old" 2>/dev/null
        : > "$LOG_FILE"
    fi
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$LOG_TAG] $*" >> "$LOG_FILE"
}

now() { date +%s; }

# Heartbeat comes only from the main loop, so a frozen loop looks dead.
beat() {
    T=$(now)
    echo "$T" > "$HEARTBEAT_FILE"
    echo "$T" > "$ALIVE_FILE"
}

run() {
    beat
    if [ "$HAS_TIMEOUT" = "1" ]; then
        timeout -s KILL "$CMD_TIMEOUT" "$@"
    else
        "$@"
    fi
}

write_state() { echo "$1" > "$STATE_FILE"; }

read_num() {
    V=$(cat "$1" 2>/dev/null)
    case "$V" in ''|*[!0-9]*) V=0 ;; esac
    echo "$V"
}

alive() {
    [ "$1" -gt 1 ] 2>/dev/null || return 1
    kill -0 "$1" 2>/dev/null || return 1
    STAT=$(cat "/proc/$1/stat" 2>/dev/null)
    STAT=${STAT##*) }
    case "$STAT" in Z*) return 1 ;; esac
    return 0
}

# Kill a PID from a file only if its command line matches (PIDs get reused).
kill_from_file() {
    P=$(read_num "$1")
    alive "$P" || return 0
    tr '\0' ' ' < "/proc/$P/cmdline" 2>/dev/null | grep -q "$2" || return 0
    kill "$P" 2>/dev/null
    N=0
    while alive "$P" && [ "$N" -lt 20 ]; do sleep 0.2; N=$((N + 1)); done
    alive "$P" && kill -9 "$P" 2>/dev/null
    return 0
}

stop_all() {
    kill_from_file "$SUP_PID_FILE" "firetv-remapper"
    kill_from_file "$PID_FILE" "firetv-remapper"
    kill_from_file "$LISTENER_PID_FILE" "getevent"
    rm -f "$SUP_PID_FILE" "$PID_FILE" "$LISTENER_PID_FILE" "$ALIVE_FILE" \
        "$HEARTBEAT_FILE" "$LOCK_FILE" "$DEVICE_PATH_FILE" "$EVENTS" "$KEEP_VENEZIA_FILE"
}

# ---------------------------------------------------------------- system

is_device_awake() {
    POWER=$(run dumpsys power 2>/dev/null)
    echo "$POWER" | grep -Eiq 'mWakefulness[=:][[:space:]]*(Awake|Dreaming)|mInteractive[=:][[:space:]]*true|Display Power:[[:space:]]*state=ON|mScreenOn[=:][[:space:]]*true' && return 0
    if echo "$POWER" | grep -Eiq 'mWakefulness[=:][[:space:]]*(Asleep|Dozing)' &&
       echo "$POWER" | grep -Eiq 'mInteractive[=:][[:space:]]*false|Display Power:[[:space:]]*state=OFF|mScreenOn[=:][[:space:]]*false'; then
        return 1
    fi
    return 0
}

keep_awake() {
    run settings put secure sleep_timeout 0 >/dev/null 2>&1
    run settings put global hdmi_control_auto_device_off_enabled 0 >/dev/null 2>&1
    run dumpsys deviceidle disable >/dev/null 2>&1
    log "Anti-sleep applied."
}

enable_bluetooth() {
    if ! run cmd bluetooth_manager enable >/dev/null 2>&1; then
        run settings put global bluetooth_on 1 >/dev/null 2>&1
    fi
}

restart_bluetooth() {
    T=$(now)
    LAST=$(read_num "$BT_RETRY_FILE")
    [ $((T - LAST)) -ge 0 ] && [ $((T - LAST)) -lt "$BT_COOLDOWN" ] && return 0
    echo "$T" > "$BT_RETRY_FILE"
    log "Restarting Bluetooth."
    BT_OFF=1
    run cmd bluetooth_manager disable >/dev/null 2>&1
    sleep 2
    enable_bluetooth
    BT_OFF=0
}

close_venezia() {
    [ -f "$KEEP_VENEZIA_FILE" ] && return 0
    run am crash com.amazon.venezia >/dev/null 2>&1
}

# Delayed close for the late Appstore popup. Checks the keep file after the
# wait, so a double press made meanwhile protects the store.
close_venezia_later() {
    sleep "$1"
    [ -f "$KEEP_VENEZIA_FILE" ] && return 0
    am crash com.amazon.venezia
}

# Force-stop the process that hosts the recents screen (only if configured).
close_recents() {
    [ -n "$RECENTS_PKG" ] && run am force-stop "$RECENTS_PKG" >/dev/null 2>&1
    return 0
}

# Force-stop only the apps that are running, except $1.
closeapps() {
    for APP in "$APP01_PACKAGE" "$APP02_PACKAGE" "$APP03_PACKAGE" "$APP04_PACKAGE" \
        "$APP01_PACKAGE_DOUBLE" "$APP02_PACKAGE_DOUBLE" "$APP03_PACKAGE_DOUBLE" "$APP04_PACKAGE_DOUBLE" \
        "$PRIME_PACKAGE" "$NETFLIX_PACKAGE" "$HULU_PACKAGE" "$DISNEY_PACKAGE"; do
        APP=${APP%%/*}    ; case $APP in com.amazon.tv.*) continue ;; esac
        [ -n "$APP" ] && [ "$APP" != "${1%%/*}" ] || continue
        pidof "$APP" >/dev/null 2>&1 && run am force-stop "$APP" >/dev/null 2>&1
    done
}

# am start is lighter than monkey; monkey stays as the fallback.
open_app() {
    case "$1" in
        android.settings.*) run am start -a "$1" >/dev/null 2>&1; return ;;   # settings action
        */*) run am start -n "$1" >/dev/null 2>&1; return ;;   # package/activity
    esac
    COMP=$(run cmd package resolve-activity --brief -a android.intent.action.MAIN \
        -c android.intent.category.LEANBACK_LAUNCHER "$1" 2>/dev/null | tail -n 1)
    case "$COMP" in
        */*) run am start -a android.intent.action.MAIN \
                -c android.intent.category.LEANBACK_LAUNCHER -n "$COMP" >/dev/null 2>&1 ;;
        *) run monkey -p "$1" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 ;;
    esac
}

# True only if package $1 is the app on screen. The heavy dumpsys only runs
# when the process exists, so polling this is cheap while the app is closed.
on_screen() {
    pidof "$1" >/dev/null 2>&1 || return 1
    dumpsys activity activities 2>/dev/null |
        grep -E 'mResumedActivity|topResumedActivity' | grep -q " $1/"
}

# Runs in background: if the button's original app ($2) shows up late on top,
# close it and bring ours ($1) back. A newer button press cancels it ($3).
# Checks at ~1, 2, 4, 7, 10, 15 and 20s: after the remote has been idle,
# the original app can open much later than usual.
guard_app() {
    G_START=$(now)
    for WAIT in 1 1 2 3 3 5 5; do
        sleep "$WAIT"
        [ "$(cat "$PRESS_FILE" 2>/dev/null)" = "$3" ] || return 0
        if on_screen "$2"; then
            log "$2 came up late ($(( $(now) - G_START ))s); reopening $1."
            am force-stop "$2" >/dev/null 2>&1
            open_app "$1"
        fi
    done
}

# Same idea for the Live TV button: if the Live TV app shows up late,
# close it and reopen RecentDeepLinkActivity. A newer press cancels it ($1).
# Dense checks in the first seconds (0.3, 0.6, 1.0, 1.5, 2.0, 3, 4, 6, 9, 12,
# 17, 22s) because the guide usually appears right after the press; the
# later ones cover a remote that was idle and made Live TV open very late.
# on_screen is cheap while the Live TV process does not exist.
guard_livetv() {
    G_START=$(now)
    for WAIT in 0.3 0.3 0.4 0.5 0.5 1 1 2 3 3 5 5; do
        sleep "$WAIT"
        [ "$(cat "$PRESS_FILE" 2>/dev/null)" = "$1" ] || return 0
        if on_screen "$LIVETV_PACKAGE"; then
            log "$LIVETV_PACKAGE came up late ($(( $(now) - G_START ))s); reopening RecentDeepLinkActivity."
            am force-stop "$LIVETV_PACKAGE" >/dev/null 2>&1
            am start -n "$LIVETV_TARGET" >/dev/null 2>&1
        fi
    done
}

# Runs in background after the remote reconnects (0014 event): if the press
# that woke the remote was lost, its original app shows up with no press
# seen. Swap it for ours. A real press seen meanwhile cancels this ($1).
# Live TV is left to check_livetv_fallback when that is on.
guard_reconnect() {
    for WAIT in 1 1 2 3 3 5 5; do
        sleep "$WAIT"
        [ "$(cat "$PRESS_FILE" 2>/dev/null)" = "$1" ] || return 0
        for PAIR in "$PRIME_PACKAGE:$APP01_PACKAGE" "$NETFLIX_PACKAGE:$APP02_PACKAGE" \
            "$DISNEY_PACKAGE:$APP03_PACKAGE" "$HULU_PACKAGE:$APP04_PACKAGE"; do
            ORIG=${PAIR%%:*}; MINE=${PAIR#*:}
            pidof "$ORIG" >/dev/null 2>&1 || continue
            if on_screen "$ORIG"; then
                log "$ORIG opened by a missed press after reconnect; opening $MINE."
                LINE="reconnect"
                launch_app "$MINE" "$ORIG"
                return 0
            fi
        done
        if [ "$LIVETV_FALLBACK" != "1" ] && pidof "$LIVETV_PACKAGE" >/dev/null 2>&1 &&
           on_screen "$LIVETV_PACKAGE"; then
            log "$LIVETV_PACKAGE opened by a missed press after reconnect; redirecting."
            LINE="reconnect"
            launch_livetv
            return 0
        fi
    done
}

# Open first, clean up afterwards.
launch_app() {
    rm -f "$KEEP_VENEZIA_FILE"
    PRESS="$(now)-$LINE"
    echo "$PRESS" > "$PRESS_FILE"
    open_app "$1" || log "Failed to open $1."
    closeapps "$1"
    close_venezia
    close_venezia_later 1 >/dev/null 2>&1 &
    close_venezia_later 3 >/dev/null 2>&1 &   # late Appstore popup
    guard_app "$1" "$2" "$PRESS" >/dev/null 2>&1 &
}

# Live TV single press: open RecentDeepLinkActivity FIRST, with nothing in
# front of it. Every cleanup step runs in the background afterwards.
# The Live TV app is force-stopped twice: right away, and again after
# LIVETV_RECHECK seconds, to catch a guide the system opens a moment late
# (the system also reacts to the Live TV key, in parallel with this script).
launch_livetv() {
    rm -f "$KEEP_VENEZIA_FILE"
    PRESS="livetv-$(now)-$LINE"
    echo "$PRESS" > "$PRESS_FILE"    # also cancels a pending app guard
    run am start -n "$LIVETV_TARGET" >/dev/null 2>&1 ||
        log "Failed to open RecentDeepLinkActivity."
    (
        am force-stop "$LIVETV_PACKAGE" >/dev/null 2>&1
        closeapps ""
        close_venezia
        sleep "$LIVETV_RECHECK"
        # only if this press is still the newest one
        if [ "$(cat "$PRESS_FILE" 2>/dev/null)" = "$PRESS" ]; then
            if pidof "$LIVETV_PACKAGE" >/dev/null 2>&1; then
                am force-stop "$LIVETV_PACKAGE" >/dev/null 2>&1
                am start -n "$LIVETV_TARGET" >/dev/null 2>&1
            fi
        fi
    ) >/dev/null 2>&1 &
    close_venezia_later 3 >/dev/null 2>&1 &   # late Appstore popup
    guard_livetv "$PRESS" >/dev/null 2>&1 &
}

# Live TV double press: open the Appstore FIRST and never close it here.
# Closing the recents and the other apps happens in the background.
launch_store() {
    : > "$KEEP_VENEZIA_FILE"    # first, so pending delayed closes see it
    PRESS="store-$(now)-$LINE"
    echo "$PRESS" > "$PRESS_FILE"    # cancels pending guards
    open_app "$LIVETV_DOUBLE" || log "Failed to open $LIVETV_DOUBLE."
    (
        am force-stop "$LIVETV_PACKAGE" >/dev/null 2>&1
        close_recents
        closeapps "$LIVETV_DOUBLE"
    ) >/dev/null 2>&1 &
    guard_app "$LIVETV_DOUBLE" "$LIVETV_PACKAGE" "$PRESS" >/dev/null 2>&1 &
}

# Fallback for a missed press: the press that wakes an idle remote can be
# lost while the remote reconnects (input node recreated, listener not open
# yet), so Live TV opens and the script never sees the button. Whenever the
# Live TV app is on screen, redirect it. pidof is cheap; dumpsys only runs
# while the Live TV process exists. Skipped while a double press is waiting
# and while the Appstore is being kept open (so it never fights the store).
check_livetv_fallback() {
    [ "$LIVETV_FALLBACK" = "1" ] || return 0
    [ -z "$PEND" ] || return 0    # waiting for a possible second press
    [ -f "$KEEP_VENEZIA_FILE" ] && return 0    # Appstore is open on purpose
    [ $((T - LT_FIX)) -ge "$LIVETV_FIX_GAP" ] || [ "$T" -lt "$LT_FIX" ] || return 0
    pidof "$LIVETV_PACKAGE" >/dev/null 2>&1 || return 0
    on_screen "$LIVETV_PACKAGE" || return 0
    LT_FIX=$T
    touch "$LOCK_FILE"; write_state "HANDLING_LIVE_TV_FALLBACK"
    log "Live TV on screen without a seen press; redirecting to RecentDeepLinkActivity."
    LINE="fallback"
    launch_livetv
    rm -f "$LOCK_FILE"
    [ -n "$LISTENER" ] && write_state "MONITORING" || write_state "RECOVERING_LISTENER"
}

# ---------------------------------------------------------------- device

det_flush() {
    if [ "$DET_MATCH" = "1" ] && [ -n "$DET_CUR" ]; then
        [ -z "$DET_FIRST" ] && DET_FIRST="$DET_CUR"
        [ "$DET_HASKEYS" = "1" ] && [ -z "$DET_BEST" ] && DET_BEST="$DET_CUR"
    fi
}

det_check_keys() {
    case "$1" in
        *"$TARGET_EVENT_NETFLIX"*|*"$TARGET_EVENT_PRIMEVIDEO"*|*"$TARGET_EVENT_DISNEY"*|*"$TARGET_EVENT_HULU"*) DET_HASKEYS=1 ;;
    esac
}

find_target_device() {
    DET_CUR=""; DET_MATCH=0; DET_HASKEYS=0; DET_IN_KEY=0
    DET_FIRST=""; DET_BEST=""
    CR=$(printf '\r')
    run getevent -i > "$DEVICES_FILE" 2>&1
    while IFS= read -r L || [ -n "$L" ]; do
        L=${L%"$CR"}
        case "$L" in
            "add device "*) det_flush; DET_CUR=${L##* }; DET_MATCH=0; DET_HASKEYS=0; DET_IN_KEY=0 ;;
            *"name:"*"$REMOTE_NAME"*) DET_MATCH=1 ;;
            *"KEY (0001):"*) DET_IN_KEY=1; det_check_keys "$L" ;;
            *"):"*) DET_IN_KEY=0 ;;
            *) [ "$DET_IN_KEY" = "1" ] && det_check_keys "$L" ;;
        esac
    done < "$DEVICES_FILE"
    det_flush
    FOUND=${DET_BEST:-$DET_FIRST}
}

# Is the remote connected? /proc is cheap; getevent -i is the fallback.
remote_present() {
    if [ -r /proc/bus/input/devices ]; then
        grep -q "$REMOTE_NAME" /proc/bus/input/devices 2>/dev/null
        return $?
    fi
    find_target_device
    [ -n "$FOUND" ]
}

# ---------------------------------------------------------------- listener

# Listens on ALL input devices (no device path): getevent watches /dev/input
# and opens new nodes by itself, so when the idle remote wakes up and its
# node is recreated, the listener stays alive and can catch that first press.
# -q (before -t) hides the "add device" lines. getevent only flushes its
# output when it exits, so it runs for a few events at a time. 3 instead of 1:
# when the idle remote reconnects it sends a 0014 (EV_REP) event right before
# the button, and with -c 1 the button fell in the gap while getevent restarted.
# A normal press + release has at least 3 events, so this adds no delay.
GETEVENT_COUNT=4
spawn_getevent() {
    getevent -q -t -c "$GETEVENT_COUNT" > "$EVENTS" 2>/dev/null &
    LISTENER=$!
    echo "$LISTENER" > "$LISTENER_PID_FILE"
}

# Copies the event lines out of $EVENTS (spawn_getevent truncates it).
read_events() {
    : > "$EVENTS_CUR"
    while IFS= read -r L || [ -n "$L" ]; do
        case "$L" in
            *"/dev/input/"*": "*) echo "$L" >> "$EVENTS_CUR" ;;
        esac
    done < "$EVENTS"
    [ -s "$EVENTS_CUR" ]
}

start_listener() {
    if ! : > "$EVENTS"; then
        log "ERROR: cannot write $EVENTS."
        return 1
    fi
    spawn_getevent
    STARTED=$(now)
    LAST_EVENT=$STARTED
    TICK=0
    write_state "MONITORING"
}

stop_listener() {
    if [ -n "$LISTENER" ]; then
        kill "$LISTENER" 2>/dev/null
        sleep 0.2
        alive "$LISTENER" && kill -9 "$LISTENER" 2>/dev/null
        wait "$LISTENER" 2>/dev/null
        LISTENER=""
    fi
    rm -f "$LISTENER_PID_FILE" "$EVENTS" "$EVENTS_CUR"
}

# Monotonic clock in hundredths of a second (same base as event timestamps).
uptime_cs() {
    U=$(cat /proc/uptime 2>/dev/null)
    U=${U%% *}
    case "$U" in
        *.??) echo $(( ${U%.*} * 100 + 1${U#*.} - 100 )) ;;
        *) echo $(( $(date +%s) * 100 )) ;;
    esac
}

# Timestamp of the event in $LINE, in hundredths of a second.
event_cs() {
    TS=${LINE#*\[}
    TS=${TS%%\]*}
    TS=${TS##* }
    case "$TS" in
        *.??????) F=${TS#*.}; echo $(( ${TS%.*} * 100 + 1${F%????} - 100 )) ;;
        *) uptime_cs ;;
    esac
}

fire() {    # $1 name, $2 app to open, $3 original app
    touch "$LOCK_FILE"; write_state "HANDLING_$1"
    log "$1: opening $2."
    BUTTON_TS=$(now)
    case "$2" in
        recents) LT_FIX=$BUTTON_TS; launch_livetv ;;
        "$LIVETV_DOUBLE") LT_FIX=$BUTTON_TS; launch_store ;;
        *) launch_app "$2" "$3" ;;
    esac
    rm -f "$LOCK_FILE"; write_state "MONITORING"
}

# Opens the single-press app of the button waiting for a second press.
fire_pending() {
    [ -n "$PEND" ] || return 0
    N=$PEND; PEND=""
    LINE=$PEND_LINE
    fire "$N" "$PEND_APP" "$PEND_ORIG"
}

pending_expired() {
    [ -n "$PEND" ] && [ $(( $(uptime_cs) - PEND_SEEN )) -gt "$DOUBLE_CS" ]
}

# $1 name, $2 single app, $3 original app, $4 double app
open_button() {
    E=$(event_cs)
    if [ "$PEND" = "$1" ] && [ $((E - PEND_EV)) -le "$DOUBLE_CS" ]; then
        PEND=""
        fire "$1" "$4" "$3"
        return 0
    fi
    # another button, or too late to pair: the newest press wins
    [ "$PEND" = "$1" ] && fire_pending
    PEND=""
    if [ -z "$4" ]; then fire "$1" "$2" "$3"; return 0; fi
    PEND=$1; PEND_APP=$2; PEND_ORIG=$3; PEND_LINE=$LINE
    PEND_EV=$E; PEND_SEEN=$(uptime_cs)
    BUTTON_TS=$(now)
    echo "wait-$PEND_SEEN" > "$PRESS_FILE"   # cancels pending guards
}

# Live TV button: the 1st press opens LIVETV_TARGET at once (no waiting for a
# second press). A 2nd press within DOUBLE_CS opens LIVETV_DOUBLE (Appstore).
livetv_button() {
    E=$(event_cs)
    [ -n "$PEND" ] && fire_pending      # another button was waiting: resolve it first
    if [ -n "$LIVETV_DOUBLE" ] && [ "$LT_PREV" -gt 0 ] &&
       [ $((E - LT_PREV)) -ge 0 ] && [ $((E - LT_PREV)) -le "$DOUBLE_CS" ]; then
        LT_PREV=0
        fire LIVE_TV "$LIVETV_DOUBLE" "$LIVETV_PACKAGE"
    else
        LT_PREV=$E
        fire LIVE_TV recents "$LIVETV_PACKAGE"
    fi
}

handle_event() {
    [ "$DEBUG" = "1" ] && log "EVENT: [$LINE]"
    case "$LINE" in
        *" 0001 $TARGET_EVENT_PRIMEVIDEO 00000001"*) LT_SCAN=0; open_button PRIMEVIDEO "$APP01_PACKAGE" "$PRIME_PACKAGE" "$APP01_PACKAGE_DOUBLE" ;;
        *" 0001 $TARGET_EVENT_NETFLIX 00000001"*) LT_SCAN=0; open_button NETFLIX "$APP02_PACKAGE" "$NETFLIX_PACKAGE" "$APP02_PACKAGE_DOUBLE" ;;
        *" 0001 $TARGET_EVENT_DISNEY 00000001"*) LT_SCAN=0; open_button DISNEY "$APP03_PACKAGE" "$DISNEY_PACKAGE" "$APP03_PACKAGE_DOUBLE" ;;
        *" 0001 $TARGET_EVENT_HULU 00000001"*) LT_SCAN=0; open_button HULU "$APP04_PACKAGE" "$HULU_PACKAGE" "$APP04_PACKAGE_DOUBLE" ;;
        # Live TV sends this scan code on press AND release; only the key
        # line that follows tells them apart (1 = press, 0 = release).
        *" 0004 0004 000c008d"*) LT_SCAN=1 ;;
        *" 0004 0004 "*) LT_SCAN=0 ;;
        *" 0001 "????" 00000001"*)
            [ "$LT_SCAN" = "1" ] || return 0
            LT_SCAN=0
            livetv_button
            ;;
        *" 0001 "????" 0000000"*) LT_SCAN=0 ;;
        *": 0014 "*)
            # The remote just reconnected after being idle. If the press that
            # woke it is lost anyway, watch for the original app it opened.
            T=$(now)
            # Skip if a button was just handled (don't cancel its guard).
            [ $((T - BUTTON_TS)) -ge 0 ] && [ $((T - BUTTON_TS)) -lt 3 ] && return 0
            if [ $((T - RECONNECT_TS)) -ge 5 ] || [ "$T" -lt "$RECONNECT_TS" ]; then
                RECONNECT_TS=$T
                PRESS="reconnect-$T"
                echo "$PRESS" > "$PRESS_FILE"
                log "Remote reconnected; watching for original apps for 20s."
                guard_reconnect "$PRESS" >/dev/null 2>&1 &
            fi
            ;;
    esac
}

# ---------------------------------------------------------------- worker

worker_exit() {
    stop_listener
    [ "$BT_OFF" = "1" ] && enable_bluetooth
    rm -f "$LOCK_FILE"
}

worker() {
    echo $$ > "$PID_FILE"
    trap 'exit 0' INT TERM
    trap worker_exit EXIT
    write_state "STARTING"
    rm -f "$LOCK_FILE"
    BT_OFF=0; LISTENER=""; LT_SCAN=0; LT_FIX=0; RECONNECT_TS=0; BUTTON_TS=0; PEND=""; LT_PREV=0
    enable_bluetooth      # in case a previous copy died mid-restart
    close_venezia
    keep_awake
    AWAKE=1; LAST_CHECK=0; MISSING_SINCE=$(now); FAILS=0; REMOTE_OK=-1
    log "Worker started."

    while :; do
        # Handle events first; housekeeping runs about every second.
        if [ -n "$LISTENER" ]; then
            if [ ! -s "$EVENTS" ] && kill -0 "$LISTENER" 2>/dev/null && [ "$TICK" -lt 20 ] && ! pending_expired; then
                sleep 0.05
                TICK=$((TICK + 1))
                continue
            fi
            if [ -s "$EVENTS" ] || ! alive "$LISTENER"; then
                wait "$LISTENER" 2>/dev/null
                if read_events; then
                    spawn_getevent          # listen again before acting
                    LAST_EVENT=$(now)
                    FAILS=0
                    # fd 3, so commands run by the handlers can't eat the lines
                    while IFS= read -r LINE <&3; do
                        handle_event
                    done 3< "$EVENTS_CUR"
                    [ "$TICK" -lt 20 ] && continue
                else
                    log "Listener died."
                    [ $(( $(now) - STARTED )) -lt 10 ] && FAILS=$((FAILS + 1))
                    stop_listener
                    write_state "RECOVERING_LISTENER"
                    if [ "$FAILS" -ge 7 ]; then
                        FAILS=0
                        log "Listener keeps dying; waiting 10s."
                        sleep 10
                    fi
                    sleep 1
                fi
            fi
            TICK=0
        fi

        # No second press arrived (unread events are handled first).
        [ ! -s "$EVENTS" ] && pending_expired && fire_pending

        beat
        T=$(now)

        # Safety net: Live TV on screen from a press the listener still missed.
        check_livetv_fallback

        if [ $((T - LAST_CHECK)) -ge "$CHECK_EVERY" ] || [ "$T" -lt "$LAST_CHECK" ]; then
            LAST_CHECK=$T
            if is_device_awake; then
                if [ "$AWAKE" = "0" ]; then
                    log "Woke up; reopening listener."
                    close_venezia
                    keep_awake
                    stop_listener
                    MISSING_SINCE=$((T - BT_MISSING + 15))
                fi
                AWAKE=1
            else
                [ "$AWAKE" = "1" ] && { log "Display off."; keep_awake; }
                AWAKE=0
            fi

            if [ -n "$LISTENER" ]; then
                if [ $((T - LAST_EVENT)) -ge "$IDLE_REFRESH" ]; then
                    stop_listener
                fi
            fi

            # Remote presence only drives the Bluetooth recovery; the
            # listener keeps running either way.
            if remote_present; then
                [ "$REMOTE_OK" = "1" ] || log "$REMOTE_NAME connected."
                REMOTE_OK=1
                MISSING_SINCE=$T
            else
                [ "$REMOTE_OK" = "0" ] || log "$REMOTE_NAME not connected."
                REMOTE_OK=0
                if [ "$AWAKE" = "1" ] && [ $((T - MISSING_SINCE)) -ge "$BT_MISSING" ]; then
                    restart_bluetooth
                    MISSING_SINCE=$(now)
                fi
            fi
        fi

        if [ -z "$LISTENER" ]; then
            start_listener || { sleep 5; continue; }
            log "Listening on all input devices."
        fi
    done
}

# ---------------------------------------------------------------- supervisor

supervisor_exit() {
    kill_from_file "$PID_FILE" "firetv-remapper"
    kill_from_file "$LISTENER_PID_FILE" "getevent"
    rm -f "$SUP_PID_FILE" "$PID_FILE" "$ALIVE_FILE" "$HEARTBEAT_FILE" "$EVENTS"
    write_state "STOPPED"
}

supervisor() {
    trap '' HUP
    trap 'exit 0' INT TERM
    trap supervisor_exit EXIT
    echo $$ > "$SUP_PID_FILE"
    log "Supervisor started (PID $$)."
    while :; do
        beat
        sh "$SCRIPT_PATH" worker &
        W=$!
        while alive "$W"; do
            sleep 5 &
            wait $!
            AGE=$(( $(now) - $(read_num "$HEARTBEAT_FILE") ))
            if [ "$AGE" -gt "$STALE_LIMIT" ] && alive "$W"; then
                log "Worker frozen for ${AGE}s; killing."
                kill -9 "$W" 2>/dev/null
            fi
        done
        wait "$W" 2>/dev/null
        log "Worker exited; restarting in 3s."
        kill_from_file "$LISTENER_PID_FILE" "getevent"
        sleep 3
    done
}

# ---------------------------------------------------------------- entry

case "$1" in
    supervise) supervisor ;;
    worker) trap '' HUP; worker ;;
    stop) stop_all; write_state "STOPPED"; echo "Stopped." ;;
    status)
        echo "state=$(cat "$STATE_FILE" 2>/dev/null)"
        echo "supervisor=$(cat "$SUP_PID_FILE" 2>/dev/null) worker=$(cat "$PID_FILE" 2>/dev/null)"
        echo "heartbeat_age=$(( $(now) - $(read_num "$HEARTBEAT_FILE") ))s"
        ;;
    *)
        stop_all
        if command -v setsid >/dev/null 2>&1; then
            setsid sh "$SCRIPT_PATH" supervise </dev/null >>"$LOG_FILE" 2>&1 &
        else
            nohup sh "$SCRIPT_PATH" supervise </dev/null >>"$LOG_FILE" 2>&1 &
        fi
        sleep 1
        echo "Started."
        ;;
esac
