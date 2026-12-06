#!/system/bin/sh
# 卸载：停掉守护进程和看门狗，把屏幕常亮恢复成系统默认
LOG=/data/adb/tv-mode.log

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG"; }

for f in /data/adb/tv-mode.wd.pid /data/adb/tv-mode.pid; do
    [ -f "$f" ] || continue
    p=$(cat "$f" 2>/dev/null)
    [ -n "$p" ] && kill "$p" 2>/dev/null
    rm -f "$f"
done

svc power stayon false >/dev/null 2>&1
rm -f /data/adb/tv-mode.active

log "模块被卸载，守护进程已停止，屏幕常亮已恢复默认"
exit 0
