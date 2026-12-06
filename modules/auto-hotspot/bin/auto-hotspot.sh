#!/system/bin/sh
# auto-hotspot daemon
# Starts the Wi-Fi hotspot on boot and/or when a charger is plugged in.

CONF=/data/adb/auto-hotspot.conf
LOG=/data/adb/auto-hotspot.log
PIDF=/data/adb/auto-hotspot.pid
MDIR=${0%/*}/..          # 模块目录，用来识别 Magisk 的禁用标记

load_conf() {
    [ -f "$CONF" ] && . "$CONF"
    [ -z "$ENABLE" ]       && ENABLE=1
    [ -z "$SSID" ]         && SSID=Phone-AP
    [ -z "$PASSWORD" ]     && PASSWORD=12345678
    [ -z "$SEC" ]          && SEC=wpa2
    [ -z "$BAND" ]         && BAND=auto
    [ -z "$ON_BOOT" ]      && ON_BOOT=1
    [ -z "$ON_CHARGER" ]   && ON_CHARGER=1
    [ -z "$OFF_ON_UNPLUG" ] && OFF_ON_UNPLUG=0
    [ -z "$INTERVAL" ]     && INTERVAL=10
    return 0
}

load_conf


log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG"
}

if [ -f "$LOG" ]; then
    sz=$(wc -c < "$LOG" 2>/dev/null)
    [ -n "$sz" ] && [ "$sz" -gt 131072 ] && : > "$LOG"
fi

if [ -f "$PIDF" ]; then
    old=$(cat "$PIDF" 2>/dev/null)
    if [ -n "$old" ] && [ -d "/proc/$old" ]; then
        # 重启后 PID 会被别的进程复用，必须确认命令行是本脚本才算存活
        oldcmd=$(tr '\0' ' ' < "/proc/$old/cmdline" 2>/dev/null)
        case "$oldcmd" in
            *auto-hotspot*) exit 0 ;;
            *) log "pid=$old 已被其他进程占用（$oldcmd），清理旧锁" ;;
        esac
    fi
fi
echo $$ > "$PIDF"

# wait for boot to finish
i=0
while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ] && [ $i -lt 180 ]; do
    sleep 2
    i=$((i + 1))
done
# give the connectivity service a moment
sleep 15

ap_running() {
    /system/bin/ip link 2>/dev/null | grep -qE '^[0-9]+: (ap0|softap0|wlan1|swlan0).*'
}

charging() {
    found=0
    for f in /sys/class/power_supply/*/online; do
        [ -e "$f" ] || continue
        found=1
        [ "$(cat "$f" 2>/dev/null)" = "1" ] && return 0
    done
    if [ "$found" = "0" ]; then
        # no online nodes: fall back to status
        for f in /sys/class/power_supply/*/status; do
            s=$(cat "$f" 2>/dev/null)
            case "$s" in
                Charging|Full) return 0 ;;
            esac
        done
        return 1
    fi
    return 1
}

start_ap() {
    ap_running && return 0
    log "starting hotspot ssid=$SSID sec=$SEC band=$BAND"

    svc wifi enable >/dev/null 2>&1
    sleep 3

    if [ "$BAND" != "auto" ]; then
        /system/bin/cmd wifi start-softap "$SSID" "$SEC" "$PASSWORD" -b "$BAND" >> "$LOG" 2>&1 \
            && sleep 3 && ap_running && return 0
    fi

    /system/bin/cmd wifi start-softap "$SSID" "$SEC" "$PASSWORD" >> "$LOG" 2>&1
    sleep 3
    ap_running && return 0

    /system/bin/cmd tethering start --wifi >> "$LOG" 2>&1
    sleep 3
    ap_running && return 0

    log "start failed, will retry next round"
    return 1
}

stop_ap() {
    ap_running || return 0
    log "stopping hotspot"
    /system/bin/cmd wifi stop-softap >> "$LOG" 2>&1
    sleep 2
    ap_running || return 0
    /system/bin/cmd tethering stop --wifi >> "$LOG" 2>&1
    sleep 2
    return 0
}

log "started, ssid=$SSID on_boot=$ON_BOOT on_charger=$ON_CHARGER off_on_unplug=$OFF_ON_UNPLUG"

# 模块被禁用 / 配置 ENABLE=0：关掉热点并退出，别空转
shutdown() {
    log "收尾：$1 -> 关闭热点并退出"
    stop_ap
    rm -f "$PIDF"
    exit 0
}

check_stop() {
    [ -f "$MDIR/disable" ] && shutdown "模块已在 Magisk 里被禁用"
    [ "$ENABLE" = "0" ] && shutdown "配置 ENABLE=0"
    return 0
}

# --- boot trigger ---
if [ "$ON_BOOT" = "1" ]; then
    start_ap
fi

# --- charger trigger loop ---
want_ap=$(ap_running && echo 1 || echo 0)
last_charge=""
round=0

while true; do
    load_conf            # 改 conf 不用重启守护进程
    check_stop
    round=$((round + 1))
    if charging; then cur=1; else cur=0; fi

    if [ "$cur" = "1" ]; then
        [ "$ON_CHARGER" = "1" ] && want_ap=1
    else
        # ON_BOOT=1 means "keep it on"; unplug-close only applies when the
        # hotspot is not required to stay on at boot
        if [ "$OFF_ON_UNPLUG" = "1" ] && [ "$ON_BOOT" != "1" ]; then
            want_ap=0
        fi
    fi

    if [ "$cur" != "$last_charge" ]; then
        log "charger state changed: $cur (want_ap=$want_ap)"
        last_charge=$cur
    fi

    if [ "$want_ap" = "1" ] && ! ap_running; then
        start_ap
    elif [ "$want_ap" = "0" ] && ap_running; then
        stop_ap
    fi

    sleep "$INTERVAL"
done
