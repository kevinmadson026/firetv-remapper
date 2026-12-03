#!/system/bin/sh
# Fire TV Remote Button Remapper - watchdog/recovery edition (Optimized)
# Keep this file at /sdcard/firetv-remapper.sh and run with a shell
# that has the same permissions as the original remapper.

BASE_DIR="/sdcard"
PID_FILE="$BASE_DIR/firetv-remapper.pid"
HEARTBEAT_FILE="$BASE_DIR/firetv-remapper.heartbeat"
STATE_FILE="$BASE_DIR/firetv-remapper.state"
LOCK_FILE="$BASE_DIR/firetv-remapper.lock"
ALIVE_FILE="$BASE_DIR/firetv-remapper.alive"
LISTENER_PID_FILE="$BASE_DIR/firetv-remapper.listener.pid"
DISCOVERY_PID_FILE="$BASE_DIR/firetv-remapper.discovery.pid"
EVENT_FILE="$BASE_DIR/firetv-remapper.event"
DEVICES_FILE="$BASE_DIR/firetv-remapper.devices"
DEVICE_PATH_FILE="$BASE_DIR/firetv-remapper.device"
RESCAN_FILE="$BASE_DIR/firetv-remapper.rescan"
BT_RETRY_FILE="$BASE_DIR/firetv-remapper.btretry"
GUARD_FILE="$BASE_DIR/firetv-remapper.guard"
GUARD_RETRY_FILE="$BASE_DIR/firetv-remapper.guard-retries"
SCRIPT_PATH="$BASE_DIR/firetv-remapper.sh"
LOG_FILE="$BASE_DIR/firetv-remapper.log"
LOG_TAG="firetv-remapper"
REMOTE_NAME="Amazon Fire TV Remote"

APP01_PACKAGE="com.google.android.youtube.tv" # Prime Video button
APP02_PACKAGE="org.xbmc.kodi"                  # Netflix button
APP03_PACKAGE="org.videolan.vlc"               # Disney+ button
APP04_PACKAGE="com.esaba.downloader"           # Hulu button

PRIME_PACKAGE="com.amazon.firebat"
NETFLIX_PACKAGE="com.netflix.ninja"
HULU_PACKAGE="com.hulu.plus"
DISNEY_PACKAGE="com.disney.disneyplus"

TARGET_EVENT_PRIMEVIDEO="02e9"
TARGET_EVENT_NETFLIX="02e8"
TARGET_EVENT_DISNEY="02ea"
TARGET_EVENT_HULU="02eb"

MAIN_PID=$$

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$LOG_TAG] $*"
}

write_state() {
    PREV_STATE=$(cat "$STATE_FILE" 2>/dev/null)
    echo "$1" > "$STATE_FILE"
    case "$1" in
        WAITING_DEVICE)
            case "$PREV_STATE" in
                MONITORING|RECOVERING_DEVICE|HANDLING_*)
                    log "State $PREV_STATE -> WAITING_DEVICE; reconnecting remote."
                    reconnect_bluetooth
                    ;;
            esac
            ;;
    esac
}

is_device_awake() {
    POWER_STATE=$(dumpsys power 2>/dev/null)
    echo "$POWER_STATE" | grep -Eiq 'mWakefulness[=:][[:space:]]*(Awake|Dreaming)|mInteractive[=:][[:space:]]*true|Display Power:[[:space:]]*state=ON|mScreenOn[=:][[:space:]]*true' && return 0
    if echo "$POWER_STATE" | grep -Eiq 'mWakefulness[=:][[:space:]]*(Asleep|Dozing)' &&
       echo "$POWER_STATE" | grep -Eiq 'mInteractive[=:][[:space:]]*false|Display Power:[[:space:]]*state=OFF|mScreenOn[=:][[:space:]]*false'; then
        return 1
    fi
    return 0
}

keep_awake() {
    settings put secure sleep_timeout 0 >/dev/null 2>&1
    settings put global hdmi_control_auto_device_off_enabled 0 >/dev/null 2>&1
    dumpsys deviceidle disable >/dev/null 2>&1
    echo "$LOG_TAG" > /sys/power/wake_lock 2>/dev/null || true
    log "Anti-sleep applied; sleep_timeout=$(settings get secure sleep_timeout 2>/dev/null), HDMI auto-off=$(settings get global hdmi_control_auto_device_off_enabled 2>/dev/null)"
}

reconnect_bluetooth() {
    NOW=$(date +%s)
    PREV_RETRY=$(cat "$BT_RETRY_FILE" 2>/dev/null)
    case "$PREV_RETRY" in ''|*[!0-9]*) PREV_RETRY=0 ;; esac
    [ $((NOW - PREV_RETRY)) -lt 12 ] && return 0
    echo "$NOW" > "$BT_RETRY_FILE"
    log "Restarting Bluetooth to recreate remote input node."
    cmd bluetooth_manager disable >/dev/null 2>&1
    sleep 1
    if ! cmd bluetooth_manager enable >/dev/null 2>&1; then
        settings put global bluetooth_on 0 >/dev/null 2>&1
        sleep 1
        settings put global bluetooth_on 1 >/dev/null 2>&1
    fi
    log "Bluetooth restart requested."
}

proc_state() {
    [ -r "/proc/$1/stat" ] || return 1
    STAT_LINE=$(cat "/proc/$1/stat" 2>/dev/null) || return 1
    STAT_REST=${STAT_LINE##*) }
    set -- $STAT_REST
    echo "$1"
}

pid_is_number() {
    case "$1" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac
}

pid_is_our_child() {
    CHILD="$1"
    pid_is_number "$CHILD" || return 1
    PPID_NOW=$(ps -o PPID= -p "$CHILD" 2>/dev/null | tr -d ' ')
    [ "$PPID_NOW" = "$MAIN_PID" ]
}

unblock_getevent() {
    echo 1 > "$RESCAN_FILE"
    LP=$(cat "$LISTENER_PID_FILE" 2>/dev/null)
    if pid_is_our_child "$LP"; then
        kill "$LP" 2>/dev/null
    fi
    DP=$(cat "$DISCOVERY_PID_FILE" 2>/dev/null)
    if pid_is_our_child "$DP"; then
        kill "$DP" 2>/dev/null
    fi
}

stop_owned_getevent() {
    LP=$(cat "$LISTENER_PID_FILE" 2>/dev/null)
    if pid_is_our_child "$LP"; then
        kill "$LP" 2>/dev/null
        sleep 0.2
        kill -9 "$LP" 2>/dev/null
    fi
    DP=$(cat "$DISCOVERY_PID_FILE" 2>/dev/null)
    if pid_is_our_child "$DP"; then
        kill "$DP" 2>/dev/null
        sleep 0.2
        kill -9 "$DP" 2>/dev/null
    fi
    rm -f "$LISTENER_PID_FILE" "$DISCOVERY_PID_FILE"
}

stop_previous_instance() {
    OLD_PID=$(cat "$PID_FILE" 2>/dev/null)
    if pid_is_number "$OLD_PID" && [ "$OLD_PID" != "$MAIN_PID" ]; then
        log "Stopping previous instance PID $OLD_PID."
        OLD_LP=$(cat "$LISTENER_PID_FILE" 2>/dev/null)
        OLD_DP=$(cat "$DISCOVERY_PID_FILE" 2>/dev/null)
        for P in "$OLD_LP" "$OLD_DP"; do
            pid_is_number "$P" && kill "$P" 2>/dev/null
        done
        kill "$OLD_PID" 2>/dev/null
        sleep 0.5
        kill -9 "$OLD_PID" 2>/dev/null
    fi
    # Limpa qualquer getevent órfão no sistema sem matar o processo atual
    pkill -9 -f "getevent" >/dev/null 2>&1

    for pid in $(pgrep -f "firetv-remapper.sh"); do
        if [ "$pid" != "$MAIN_PID" ]; then
            log "Matando instância órfã anterior (PID: $pid)"
            kill -9 "$pid" 2>/dev/null
        fi
    done

    rm -f "$LISTENER_PID_FILE" "$DISCOVERY_PID_FILE" "$EVENT_FILE" "$ALIVE_FILE" "$GUARD_FILE"
}

pulse_worker() {
    while [ -f "$PID_FILE" ] && [ "$(cat "$PID_FILE" 2>/dev/null)" = "$MAIN_PID" ]; do
        date +%s > "$ALIVE_FILE"
        sleep 1
    done
}

cleanup() {
    CURRENT_PID=$(cat "$PID_FILE" 2>/dev/null)
    if [ "$CURRENT_PID" = "$MAIN_PID" ]; then
        log "Stopping service and owned workers."
        stop_owned_getevent
        [ -n "$PULSE_PID" ] && kill "$PULSE_PID" 2>/dev/null
        [ -n "$SLEEP_GUARD_PID" ] && kill "$SLEEP_GUARD_PID" 2>/dev/null
        [ -n "$LISTENER_GUARD_PID" ] && kill "$LISTENER_GUARD_PID" 2>/dev/null
        [ -n "$SAFETY_WATCHDOG_PID" ] && kill "$SAFETY_WATCHDOG_PID" 2>/dev/null
        write_state "STOPPED"
        rm -f "$ALIVE_FILE" "$HEARTBEAT_FILE" "$PID_FILE" "$LOCK_FILE" \
            "$LISTENER_PID_FILE" "$DISCOVERY_PID_FILE" "$EVENT_FILE" "$DEVICES_FILE" \
            "$DEVICE_PATH_FILE" "$RESCAN_FILE" "$BT_RETRY_FILE" "$GUARD_FILE" "$GUARD_RETRY_FILE"
    fi
    exit 0
}

stop_previous_instance
echo "$MAIN_PID" > "$PID_FILE"
write_state "STARTING"
trap cleanup INT TERM HUP EXIT

closeapps() {
    am force-stop "$APP01_PACKAGE" >/dev/null 2>&1
    am force-stop "$APP02_PACKAGE" >/dev/null 2>&1
    am force-stop "$APP03_PACKAGE" >/dev/null 2>&1
    am force-stop "$APP04_PACKAGE" >/dev/null 2>&1
    am force-stop "$PRIME_PACKAGE" >/dev/null 2>&1
    am force-stop "$NETFLIX_PACKAGE" >/dev/null 2>&1
    am force-stop "$HULU_PACKAGE" >/dev/null 2>&1
    am force-stop "$DISNEY_PACKAGE" >/dev/null 2>&1
    am force-stop "com.amazon.venezia" >/dev/null 2>&1
}

close_venezia() {
    am force-stop "com.amazon.venezia" >/dev/null 2>&1
}

close_venezia
log "Amazon Appstore force-stopped."
keep_awake

# Parse getevent -i and select remote by device name
DET_CUR=""
DET_MATCH=0
DET_HASKEYS=0
DET_IN_KEY=0
DET_FIRST=""
DET_BEST=""

det_flush() {
    if [ "$DET_MATCH" = "1" ] && [ -n "$DET_CUR" ]; then
        [ -z "$DET_FIRST" ] && DET_FIRST="$DET_CUR"
        if [ "$DET_HASKEYS" = "1" ] && [ -z "$DET_BEST" ]; then
            DET_BEST="$DET_CUR"
        fi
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
    rm -f "$DEVICES_FILE"
    getevent -i > "$DEVICES_FILE" 2>&1 &
    GEPID=$!
    echo "$GEPID" > "$DISCOVERY_PID_FILE"
    N=0
    while kill -0 "$GEPID" 2>/dev/null && [ "$N" -lt 15 ]; do
        sleep 0.2
        N=$((N + 1))
    done
    if kill -0 "$GEPID" 2>/dev/null; then
        log "getevent -i discovery timeout; terminating PID $GEPID."
        kill "$GEPID" 2>/dev/null
        sleep 0.2
        kill -9 "$GEPID" 2>/dev/null
    fi
    wait "$GEPID" 2>/dev/null
    rm -f "$DISCOVERY_PID_FILE"

    while IFS= read -r LINE || [ -n "$LINE" ]; do
        LINE=${LINE%"$CR"}
        case "$LINE" in
            "add device "*) det_flush; DET_CUR=${LINE##* }; DET_MATCH=0; DET_HASKEYS=0; DET_IN_KEY=0 ;;
            *"name:"*"$REMOTE_NAME"*) DET_MATCH=1 ;;
            *"KEY (0001):"*) DET_IN_KEY=1; det_check_keys "$LINE" ;;
            *"):"*) DET_IN_KEY=0 ;;
            *) [ "$DET_IN_KEY" = "1" ] && det_check_keys "$LINE" ;;
        esac
    done < "$DEVICES_FILE"
    det_flush
    [ -n "$DET_BEST" ] && echo "$DET_BEST" || echo "$DET_FIRST"
}

debug_dump() {
    DBG_GE="$BASE_DIR/firetv-remapper.debug.getevent"
    getevent -i > "$DBG_GE" 2>&1 &
    DGPID=$!
    N=0
    while kill -0 "$DGPID" 2>/dev/null && [ "$N" -lt 10 ]; do
        sleep 0.2
        N=$((N + 1))
    done
    kill "$DGPID" 2>/dev/null
    wait "$DGPID" 2>/dev/null
    {
        echo "== $(date)"
        echo "== id"; id
        echo "== PATH"; echo "$PATH"
        echo "== state"; cat "$STATE_FILE" 2>/dev/null
        echo "== device"; cat "$DEVICE_PATH_FILE" 2>/dev/null
        echo "== getevent -i"; head -40 "$DBG_GE" 2>/dev/null
    } > "$BASE_DIR/firetv-remapper.debug" 2>&1
}

launch_app() {
    PACKAGE="$1"
    sleep 1
    closeapps
    monkey -p "$PACKAGE" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
}

sleep_guard_worker() {
    LAST_POWER_STATE=""
    while [ -f "$PID_FILE" ] && [ "$(cat "$PID_FILE" 2>/dev/null)" = "$MAIN_PID" ]; do
        if is_device_awake; then
            if [ "$LAST_POWER_STATE" = "SLEEPING" ]; then
                CUR_STATE=$(cat "$STATE_FILE" 2>/dev/null)
                SAVED_DEV=$(cat "$DEVICE_PATH_FILE" 2>/dev/null)
                log "Fire TV woke up (state=$CUR_STATE); refreshing getevent descriptor."
                close_venezia
                keep_awake
                case "$CUR_STATE" in
                    WAITING_DEVICE|RECOVERING_DEVICE)
                        reconnect_bluetooth
                        unblock_getevent
                        ;;
                    *)
                        if [ -n "$SAVED_DEV" ] && [ ! -e "$SAVED_DEV" ]; then
                            reconnect_bluetooth
                        fi
                        unblock_getevent
                        ;;
                esac
            fi
            LAST_POWER_STATE="AWAKE"
        else
            if [ "$LAST_POWER_STATE" != "SLEEPING" ]; then
                log "Display off; keeping listener alive."
                keep_awake
            fi
            LAST_POWER_STATE="SLEEPING"
        fi
        sleep 2
    done
}

# Periodic Health Check & Recovery Guard (Every 10s check + 10m idle descriptor refresh)
listener_guard_worker() {
    LAST_RECOVERY=0
    LAST_REFRESH=$(date +%s)
    BAD_COUNT=0
    while [ -f "$PID_FILE" ] && [ "$(cat "$PID_FILE" 2>/dev/null)" = "$MAIN_PID" ]; do
        date +%s > "$GUARD_FILE"
        CUR_STATE=$(cat "$STATE_FILE" 2>/dev/null)
        LP=$(cat "$LISTENER_PID_FILE" 2>/dev/null)
        DEV=$(cat "$DEVICE_PATH_FILE" 2>/dev/null)
        NOW=$(date +%s)
        
        FAIL=0
        if [ "$CUR_STATE" = "MONITORING" ]; then
            if ! pid_is_number "$LP" || ! kill -0 "$LP" 2>/dev/null; then
                log "Guard (10s check): listener PID missing/dead."
                FAIL=1
            else
                PST=$(proc_state "$LP")
                case "$PST" in
                    Z|T) log "Guard (10s check): listener PID $LP has abnormal state $PST."; FAIL=1 ;;
                esac
            fi

            if [ -n "$DEV" ] && [ ! -e "$DEV" ]; then
                log "Guard (10s check): input node $DEV disappeared."
                FAIL=1
            elif [ -n "$DEV" ]; then
                CURRENT_ACTIVE_DEV=$(find_target_device)
                if [ -n "$CURRENT_ACTIVE_DEV" ] && [ "$CURRENT_ACTIVE_DEV" != "$DEV" ]; then
                    log "Guard (10s check): remote node changed ($DEV -> $CURRENT_ACTIVE_DEV)!"
                    FAIL=2
                fi
            fi

            if [ "$FAIL" -eq 0 ] && is_device_awake && [ $((NOW - LAST_REFRESH)) -ge 600 ]; then
                LAST_HB=$(cat "$HEARTBEAT_FILE" 2>/dev/null)
                case "$LAST_HB" in ''|*[!0-9]*) LAST_HB=0 ;; esac
                if [ $((NOW - LAST_HB)) -ge 600 ] && [ ! -f "$LOCK_FILE" ]; then
                    log "Guard: 10m idle while awake; silently refreshing getevent listener."
                    LAST_REFRESH=$NOW
                    unblock_getevent
                fi
            fi
        fi

        if [ "$FAIL" = "2" ]; then
            BAD_COUNT=2
        elif [ "$FAIL" = "1" ]; then
            BAD_COUNT=$((BAD_COUNT + 1))
        else
            BAD_COUNT=0
        fi

        if [ "$BAD_COUNT" -ge 2 ] && [ $((NOW - LAST_RECOVERY)) -ge 10 ]; then
            LAST_RECOVERY=$NOW
            LAST_REFRESH=$NOW
            BAD_COUNT=0
            log "Guard (10s check): executing fast recovery for getevent/listener."
            echo 1 > "$RESCAN_FILE"
            if pid_is_our_child "$LP"; then
                kill "$LP" 2>/dev/null
                sleep 0.3
                kill -9 "$LP" 2>/dev/null
            fi
            
            GR=$(cat "$GUARD_RETRY_FILE" 2>/dev/null)
            case "$GR" in ''|*[!0-9]*) GR=0 ;; esac
            GR=$((GR + 1))
            echo "$GR" > "$GUARD_RETRY_FILE"
            if [ "$GR" -ge 4 ]; then
                echo 0 > "$GUARD_RETRY_FILE"
                reconnect_bluetooth
            fi
        fi
        
        sleep 10
    done
}

# Safety Watchdog (Last-resort full script restart every 30m while awake)
safety_watchdog_worker() {
    ACTIVE_SECONDS=0
    while [ -f "$PID_FILE" ] && [ "$(cat "$PID_FILE" 2>/dev/null)" = "$MAIN_PID" ]; do
        sleep 30
        if is_device_awake; then
            ACTIVE_SECONDS=$((ACTIVE_SECONDS + 30))
        fi

        if [ "$ACTIVE_SECONDS" -ge 1800 ]; then
            while [ -f "$LOCK_FILE" ]; do
                sleep 0.5
            done

            log "Safety Watchdog: 30m active reached; performing clean full restart."
            pkill -9 -f "getevent" >/dev/null 2>&1
            nohup sh "$SCRIPT_PATH" > "$LOG_FILE" 2>&1 &
            sleep 0.5
            kill -TERM "$MAIN_PID" 2>/dev/null
            exit 0
        fi
    done
}

pulse_worker &
PULSE_PID=$!
sleep_guard_worker &
SLEEP_GUARD_PID=$!
listener_guard_worker &
LISTENER_GUARD_PID=$!
safety_watchdog_worker &
SAFETY_WATCHDOG_PID=$!

TARGET_DEVICE=""
DEVICE_SCAN_COUNT=0
write_state "WAITING_DEVICE"
log "Service started; waiting for remote: $REMOTE_NAME"

while [ -f "$PID_FILE" ] && [ "$(cat "$PID_FILE" 2>/dev/null)" = "$MAIN_PID" ]; do
    date +%s > "$HEARTBEAT_FILE"

    if [ -f "$RESCAN_FILE" ]; then
        rm -f "$RESCAN_FILE"
        TARGET_DEVICE=""
        log "Rescan requested."
    fi

    if [ -z "$TARGET_DEVICE" ] || [ ! -e "$TARGET_DEVICE" ]; then
        write_state "WAITING_DEVICE"
        TARGET_DEVICE=$(find_target_device)
        if [ -z "$TARGET_DEVICE" ]; then
            DEVICE_SCAN_COUNT=$((DEVICE_SCAN_COUNT + 1))
            if [ "$DEVICE_SCAN_COUNT" -eq 1 ] || [ $((DEVICE_SCAN_COUNT % 15)) -eq 0 ]; then
                log "Remote not found; rescanning. See firetv-remapper.debug."
                debug_dump
            fi
            if [ "$DEVICE_SCAN_COUNT" -eq 20 ] || [ $((DEVICE_SCAN_COUNT % 50)) -eq 0 ]; then
                is_device_awake && reconnect_bluetooth
            fi
            sleep 0.5
            continue
        fi
        DEVICE_SCAN_COUNT=0
        echo "$TARGET_DEVICE" > "$DEVICE_PATH_FILE"
        log "Remote detected at $TARGET_DEVICE."
    fi

    rm -f "$EVENT_FILE"
    write_state "MONITORING"
    getevent -t -c 1 "$TARGET_DEVICE" > "$EVENT_FILE" 2>/dev/null &
    LISTENER_PID=$!
    echo "$LISTENER_PID" > "$LISTENER_PID_FILE"

    # Vigia de segurança: impede que o wait fique preso caso o getevent congele no kernel
    (
        sleep 15
        if kill -0 "$LISTENER_PID" 2>/dev/null; then
            kill -9 "$LISTENER_PID" 2>/dev/null
        fi
    ) &
    WATCHDOG_PID=$!

    wait "$LISTENER_PID" 2>/dev/null
    kill "$WATCHDOG_PID" 2>/dev/null
    rm -f "$LISTENER_PID_FILE"

    LINE=$(cat "$EVENT_FILE" 2>/dev/null)
    rm -f "$EVENT_FILE"

    if [ -f "$RESCAN_FILE" ]; then
        rm -f "$RESCAN_FILE"
        TARGET_DEVICE=""
        rm -f "$DEVICE_PATH_FILE"
        write_state "RECOVERING_DEVICE"
        sleep 0.2
        continue
    fi

    if [ -z "$LINE" ]; then
        if [ ! -e "$TARGET_DEVICE" ]; then
            TARGET_DEVICE=""
            rm -f "$DEVICE_PATH_FILE"
        fi
        write_state "RECOVERING_DEVICE"
        sleep 0.3
        continue
    fi

    log "EVENTO BRUTO: [$LINE]"
    case "$LINE" in
        *" 0001 $TARGET_EVENT_PRIMEVIDEO 00000001"*)
            touch "$LOCK_FILE"; write_state "HANDLING_PRIMEVIDEO"
            log "Prime Video button; opening $APP01_PACKAGE."
            launch_app "$APP01_PACKAGE"; rm -f "$LOCK_FILE"
            ;;
        *" 0001 $TARGET_EVENT_NETFLIX 00000001"*)
            touch "$LOCK_FILE"; write_state "HANDLING_NETFLIX"
            log "Netflix button; opening $APP02_PACKAGE."
            launch_app "$APP02_PACKAGE"; rm -f "$LOCK_FILE"
            ;;
        *" 0001 $TARGET_EVENT_DISNEY 00000001"*)
            touch "$LOCK_FILE"; write_state "HANDLING_DISNEY"
            log "Disney+ button; opening $APP03_PACKAGE."
            launch_app "$APP03_PACKAGE"; rm -f "$LOCK_FILE"
            ;;
        *" 0001 $TARGET_EVENT_HULU 00000001"*)
            touch "$LOCK_FILE"; write_state "HANDLING_HULU"
            log "Hulu button; opening $APP04_PACKAGE."
            launch_app "$APP04_PACKAGE"; rm -f "$LOCK_FILE"
            ;;
        *" 0004 0004 000c008d"*)
            touch "$LOCK_FILE"; write_state "HANDLING_LIVE_TV"
            log "Live TV event; closing Live TV and opening RecentDeepLinkActivityDI."
            am force-stop com.amazon.tv.livetv >/dev/null 2>&1
	    closeapps
	    am start -n com.amazon.tv.launcher/.deeplink.activity.RecentDeepLinkActivityDI >/dev/null 2>&1
            rm -f "$LOCK_FILE"
	     am force-stop com.amazon.tv.livetv >/dev/null 2>&1
            ;;
    esac
done

exit 0
