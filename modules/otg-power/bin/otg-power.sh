#!/system/bin/sh
# otg-power daemon: turn on OTG VBUS and keep it on.

CONF=/data/adb/otg-power.conf
LOG=/data/adb/otg-power.log
PIDF=/data/adb/otg-power.pid

[ -f "$CONF" ] && . "$CONF"

[ -z "$MODE" ]          && MODE=keep
[ -z "$INTERVAL" ]      && INTERVAL=30
[ -z "$STARTUP_DELAY" ] && STARTUP_DELAY=20
[ -z "$OTG_PATH" ]      && OTG_PATH=auto

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG"
}

if [ -f "$LOG" ]; then
    sz=$(wc -c < "$LOG" 2>/dev/null)
    [ -n "$sz" ] && [ "$sz" -gt 131072 ] && : > "$LOG"
fi

if [ -f "$PIDF" ]; then
    old=$(cat "$PIDF" 2>/dev/null)
    [ -n "$old" ] && kill -0 "$old" 2>/dev/null && exit 0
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

otg_on
log "started, mode=$MODE node=$N"

if [ "$MODE" = "once" ]; then
    log "OTG enabled once, done"
    rm -f "$PIDF"
    exit 0
fi

while true; do
    sleep "$INTERVAL"
    otg_on 2>/dev/null
done
