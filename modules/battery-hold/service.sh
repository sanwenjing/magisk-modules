#!/system/bin/sh
MODDIR=${0%/*}

[ -f /data/adb/battery-hold.conf ] && . /data/adb/battery-hold.conf
[ "$ENABLE" = "0" ] && exit 0

DAEMON="$MODDIR/bin/battery-hold.sh"
[ -f "$DAEMON" ] || exit 0
chmod 0755 "$DAEMON" 2>/dev/null

# 必须脱离 service.sh 的会话，否则脚本退出时子进程会跟着被挂断
if command -v setsid >/dev/null 2>&1; then
    setsid sh "$DAEMON" >/dev/null 2>&1 &
else
    nohup sh "$DAEMON" >/dev/null 2>&1 &
fi

# 看门狗：守护进程被杀后自动拉起
WD="$MODDIR/bin/battery-hold-watchdog.sh"
if [ -f "$WD" ]; then
    chmod 0755 "$WD" 2>/dev/null
    if command -v setsid >/dev/null 2>&1; then
        setsid sh "$WD" >/dev/null 2>&1 &
    else
        nohup sh "$WD" >/dev/null 2>&1 &
    fi
fi
exit 0