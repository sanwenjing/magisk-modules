#!/system/bin/sh
# 移除模块：停掉守护进程、清锁，并让系统恢复真实电量读数
PIDF=/data/adb/battery-hold.pid

p=$(cat "$PIDF" 2>/dev/null)
if [ -n "$p" ] && [ -d "/proc/$p" ]; then
    c=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)
    case "$c" in
        *battery-hold*) kill "$p" 2>/dev/null ;;
    esac
fi
rm -f "$PIDF"

/system/bin/cmd battery reset >/dev/null 2>&1 || /system/bin/dumpsys battery reset >/dev/null 2>&1

exit 0