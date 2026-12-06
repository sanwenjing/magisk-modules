#!/system/bin/sh
# late_start service：禁用 USB 用途选择器的组件
MODDIR=${0%/*}
CONF=/data/adb/usb-dialog-off.conf
LOG=/data/adb/usb-dialog-off.log

[ -f "$CONF" ] && . "$CONF"

[ -z "$SET_PROP" ] && SET_PROP=1
[ -z "$COMPS" ] && COMPS="com.android.settings/.connecteddevice.usb.UsbModeChooserActivity com.android.settings/.connecteddevice.usb.UsbModeChooserReceiver com.android.settings/.UsbConfirmActivity"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG"
}

[ "$ENABLE" = "0" ] && { log "disabled by config, skip"; exit 0; }

if [ -f "$LOG" ]; then
    sz=$(wc -c < "$LOG" 2>/dev/null)
    [ -n "$sz" ] && [ "$sz" -gt 65536 ] && : > "$LOG"
fi

# 等包管理器可用
i=0
while ! /system/bin/pm list packages >/dev/null 2>&1; do
    i=$((i + 1))
    [ $i -ge 60 ] && { log "package manager not ready, give up"; exit 1; }
    sleep 2
done

if [ "$SET_PROP" = "1" ]; then
    /system/bin/setprop miui.usb.dialog 0 2>/dev/null
    log "miui.usb.dialog=$(getprop miui.usb.dialog)"
fi

for c in $COMPS; do
    pkg=${c%%/*}
    cls=${c#*/}
    cls=${cls#.}

    # 先看这个类在不在，不在就跳过，避免 pm 抛一长串 Java 异常
    if ! /system/bin/dumpsys package "$pkg" 2>/dev/null | grep -q "$cls"; then
        log "not present: $c"
        continue
    fi

    out=$(/system/bin/pm disable "$c" 2>&1)
    case "$out" in
        *"new state: disabled"*) log "disabled $c" ;;
        *) log "failed $c: $(echo "$out" | tr '\n' ' ' | cut -c1-100)" ;;
    esac
done

exit 0
