#!/system/bin/sh
# 移除模块：停掉监听进程、清锁，把 USB 功能恢复成默认的 MTP+ADB
PIDF=/data/adb/usb-rndis/watch.pid

p=$(cat "$PIDF" 2>/dev/null)
if [ -n "$p" ] && [ -d "/proc/$p" ]; then
    c=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)
    case "$c" in
        *usb-rndis-watch*|*usb-rndis/watch.sh*) kill "$p" 2>/dev/null ;;
    esac
fi
rm -f "$PIDF"

/system/bin/svc usb setFunctions mtp,adb >/dev/null 2>&1

exit 0