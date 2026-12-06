#!/system/bin/sh
# 移除模块：停掉守护进程、清锁，并关闭模块开的热点
PIDF=/data/adb/auto-hotspot.pid

p=$(cat "$PIDF" 2>/dev/null)
if [ -n "$p" ] && [ -d "/proc/$p" ]; then
    c=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)
    case "$c" in
        *auto-hotspot*) kill "$p" 2>/dev/null ;;
    esac
fi
rm -f "$PIDF"

if /system/bin/ip link 2>/dev/null | grep -qE '^[0-9]+: (ap0|softap0|wlan1|swlan0).*'; then
    /system/bin/cmd wifi stop-softap >/dev/null 2>&1
fi

exit 0