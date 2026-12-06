#!/system/bin/sh
# otg-power daemon: enable OTG VBUS and keep it on,
# but yield to USB device mode (RNDIS / MTP / ADB) when a host is connected.

CONF=/data/adb/otg-power.conf
LOG=/data/adb/otg-power.log
PIDF=/data/adb/otg-power.pid
MDIR=${0%/*}/..          # 模块目录，用来识别 Magisk 的禁用标记

load_conf() {
    [ -f "$CONF" ] && . "$CONF"
    [ -z "$ENABLE" ]        && ENABLE=1
    [ -z "$MODE" ]          && MODE=auto
    [ -z "$INTERVAL" ]      && INTERVAL=30
    [ -z "$STARTUP_DELAY" ] && STARTUP_DELAY=20
    [ -z "$OTG_PATH" ]      && OTG_PATH=auto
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
            *otg-power*) exit 0 ;;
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

sleep "$STARTUP_DELAY"

find_node() {
    if [ "$OTG_PATH" != "auto" ]; then
        if [ -w "$OTG_PATH" ]; then echo "$OTG_PATH"; else echo ""; fi
        return
    fi
    for p in \
        /sys/class/power_supply/usb/otg_switch \
        /sys/class/power_supply/battery/otg_switch \
        /sys/class/power_supply/usb/otg_enable \
        /sys/class/power_supply/usb/usb_otg \
        /sys/devices/virtual/power_supply/usb/otg_switch \
        /sys/class/qcom-smb/otg/disable ; do
        if [ -w "$p" ]; then echo "$p"; return; fi
    done
    echo ""
}

N=$(find_node)
if [ -z "$N" ]; then
    log "no writable OTG node found; set OTG_PATH= in $CONF manually"
    rm -f "$PIDF"
    exit 1
fi

otg_on() {
    case "$N" in
        *otg/disable) echo 0 > "$N" ;;
        *)            echo 1 > "$N" ;;
    esac
}

otg_off() {
    case "$N" in
        *otg/disable) echo 1 > "$N" ;;
        *)            echo 0 > "$N" ;;
    esac
}

# A UDC in "configured" state means the phone is acting as a USB device
# (RNDIS / MTP / ADB connected to a host). OTG VBUS and device mode are
# mutually exclusive on one port, so keep our hands off while that is true.
device_mode() {
    for f in /sys/class/udc/*/state; do
        [ -f "$f" ] || continue
        [ "$(cat "$f" 2>/dev/null)" = "configured" ] && return 0
    done
    return 1
}

if [ "$MODE" = "once" ]; then
    if device_mode; then
        log "USB host detected (device mode), skip enabling OTG"
    else
        otg_on
        log "OTG enabled once, node=$N"
    fi
    rm -f "$PIDF"
    exit 0
fi

last=""

# 模块被禁用 / 配置 ENABLE=0：关掉 OTG 供电并退出
shutdown() {
    log "收尾：$1 -> 关闭 OTG 并退出"
    otg_off 2>/dev/null
    rm -f "$PIDF"
    exit 0
}

check_stop() {
    [ -f "$MDIR/disable" ] && shutdown "模块已在 Magisk 里被禁用"
    [ "$ENABLE" = "0" ] && shutdown "配置 ENABLE=0"
    return 0
}

if [ "$MODE" = "keep" ]; then
    otg_on
    log "started, mode=keep node=$N (no device-mode check)"
    while true; do
        load_conf
        check_stop
        sleep "$INTERVAL"
        otg_on 2>/dev/null
    done
fi

# MODE=auto (default)
if device_mode; then
    otg_off
    last=dev
else
    otg_on
    last=on
fi
log "started, mode=auto node=$N"

while true; do
    load_conf
    check_stop
    if device_mode; then
        if [ "$last" != "dev" ]; then
            otg_off 2>/dev/null
            log "usb host connected (device mode), OTG released"
            last=dev
        fi
    else
        if [ "$last" != "on" ]; then
            otg_on 2>/dev/null
            log "usb host gone, OTG re-enabled"
            last=on
        else
            otg_on 2>/dev/null
        fi
    fi
    sleep "$INTERVAL"
done
