#!/system/bin/sh
# late_start service 阶段：拉起守护进程 + 看门狗
# 守护进程负责写 captive_portal_mode，并在模块停用时还原
MODDIR=${0%/*}

[ -f /data/adb/captive-portal-off.conf ] && . /data/adb/captive-portal-off.conf
[ "$ENABLE" = "0" ] && exit 0

DAEMON="$MODDIR/bin/captive-portal-off.sh"
[ -f "$DAEMON" ] || exit 0
chmod 0755 "$DAEMON" 2>/dev/null

# 必须脱离 service.sh 的会话，否则脚本退出时子进程会跟着被挂断
if command -v setsid >/dev/null 2>&1; then
    setsid sh "$DAEMON" >/dev/null 2>&1 &
else
    nohup sh "$DAEMON" >/dev/null 2>&1 &
fi

# 看门狗：守护进程被杀后自动拉起（由 tools/build.ps1 从 _common/watchdog.sh.tpl 渲染）
WD="$MODDIR/bin/captive-portal-off-watchdog.sh"
if [ -f "$WD" ]; then
    chmod 0755 "$WD" 2>/dev/null
    if command -v setsid >/dev/null 2>&1; then
        setsid sh "$WD" >/dev/null 2>&1 &
    else
        nohup sh "$WD" >/dev/null 2>&1 &
    fi
fi
exit 0
