#!/system/bin/sh
# late_start service 阶段
#   - 一次性动作的模块：直接干活，干完 exit
#   - 带守护进程的模块：起守护进程 + 看门狗（下面这段）
MODDIR=${0%/*}

[ -f /data/adb/my-module.conf ] && . /data/adb/my-module.conf
[ "$ENABLE" = "0" ] && exit 0

DAEMON="$MODDIR/bin/my-module.sh"
[ -f "$DAEMON" ] || exit 0
chmod 0755 "$DAEMON" 2>/dev/null

# 必须脱离 service.sh 的会话，否则脚本退出时子进程会跟着被挂断
if command -v setsid >/dev/null 2>&1; then
    setsid sh "$DAEMON" >/dev/null 2>&1 &
else
    nohup sh "$DAEMON" >/dev/null 2>&1 &
fi

# 看门狗：守护进程被杀后自动拉起（由 tools/build.ps1 从 _common/watchdog.sh.tpl 渲染）
WD="$MODDIR/bin/my-module-watchdog.sh"
if [ -f "$WD" ]; then
    chmod 0755 "$WD" 2>/dev/null
    if command -v setsid >/dev/null 2>&1; then
        setsid sh "$WD" >/dev/null 2>&1 &
    else
        nohup sh "$WD" >/dev/null 2>&1 &
    fi
fi
exit 0
