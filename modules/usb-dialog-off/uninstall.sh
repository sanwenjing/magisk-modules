#!/system/bin/sh
# 移除模块时恢复组件，避免卸载后插线仍然没有弹窗
CONF=/data/adb/usb-dialog-off.conf
LOG=/data/adb/usb-dialog-off.log

[ -f "$CONF" ] && . "$CONF"
[ -z "$COMPS" ] && COMPS="com.android.settings/.connecteddevice.usb.UsbModeChooserActivity com.android.settings/.connecteddevice.usb.UsbModeChooserReceiver com.android.settings/.UsbConfirmActivity"

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG"; }

for c in $COMPS; do
    out=$(/system/bin/pm enable "$c" 2>&1)
    case "$out" in
        *"new state: enabled"*|*"new state: default"*) log "re-enabled $c" ;;
        *) log "skip enable $c ($out)" ;;
    esac
done

/system/bin/setprop miui.usb.dialog 1 2>/dev/null

exit 0
