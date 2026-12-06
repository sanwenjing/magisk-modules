#!/system/bin/sh
# late_start service：等待开机完成，再拉起监听进程后立即退出，避免阻塞其他模块
MODDIR=${0%/*}

# 等 boot 完成（最多 3 分钟）
i=0
while [ "$(getprop sys.boot_completed)" != "1" ]; do
    i=$((i + 1))
    [ $i -gt 90 ] && break
    sleep 2
done
sleep 3

WATCH=/data/adb/usb-rndis/watch.sh
[ -f "$WATCH" ] || WATCH="$MODDIR/bin/usb-rndis-watch.sh"
[ -f "$WATCH" ] || exit 0
chmod 0755 "$WATCH" 2>/dev/null

# 防重复启动（watch.sh 内部也有 pid 锁）
if [ -f /data/adb/usb-rndis/watch.pid ]; then
    oldpid=$(cat /data/adb/usb-rndis/watch.pid 2>/dev/null)
    if [ -n "$oldpid" ] && [ -d "/proc/$oldpid" ]; then
        oldcmd=$(tr '\0' ' ' < "/proc/$oldpid/cmdline" 2>/dev/null)
        case "$oldcmd" in
            *usb-rndis-watch*|*usb-rndis/watch.sh*) exit 0 ;;
            *) rm -f /data/adb/usb-rndis/watch.pid ;;
        esac
    fi
fi

# 放到独立进程组后台运行
if command -v setsid >/dev/null 2>&1; then
    setsid sh "$WATCH" >/dev/null 2>&1 &
else
    nohup sh "$WATCH" >/dev/null 2>&1 &
fi

# 看门狗：监听进程被杀后自动拉起（它的路径由 watchdog.env 声明）
WD="$MODDIR/bin/usb-rndis-auto-watchdog.sh"
if [ -f "$WD" ]; then
    chmod 0755 "$WD" 2>/dev/null
    if command -v setsid >/dev/null 2>&1; then
        setsid sh "$WD" >/dev/null 2>&1 &
    else
        nohup sh "$WD" >/dev/null 2>&1 &
    fi
fi

exit 0
