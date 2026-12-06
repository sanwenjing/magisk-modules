#!/system/bin/sh
# late_start service stage
MODDIR=${0%/*}

[ -f /data/adb/auto-hotspot.conf ] && . /data/adb/auto-hotspot.conf
[ "$ENABLE" = "0" ] && exit 0

DAEMON="$MODDIR/bin/auto-hotspot.sh"
[ -f "$DAEMON" ] || exit 0
chmod 0755 "$DAEMON" 2>/dev/null

# 必须脱离 service.sh 的会话，否则脚本退出时子进程会跟着被挂断
if command -v setsid >/dev/null 2>&1; then
    setsid sh "$DAEMON" >/dev/null 2>&1 &
else
    nohup sh "$DAEMON" >/dev/null 2>&1 &
fi

exit 0