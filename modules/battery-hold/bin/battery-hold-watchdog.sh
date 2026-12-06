#!/system/bin/sh
# 看门狗：battery-hold 的守护进程被系统杀掉（低内存回收、手动 kill、崩溃）后自动拉起。
# 守护进程自己会在每轮循环里复查状态，这里只负责“它还活着”。
MODDIR=${0%/*}
LOG=/data/adb/battery-hold.log
PIDF=/data/adb/battery-hold.pid
WD_PID=/data/adb/battery-hold.wd.pid
DAEMON="$MODDIR/battery-hold.sh"   # 本脚本就在 bin/ 里
INTERVAL=20

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] [wd] $*" >> "$LOG"; }

alive() {
    [ -f "$PIDF" ] || return 1
    p=$(cat "$PIDF" 2>/dev/null)
    [ -n "$p" ] && [ -d "/proc/$p" ] || return 1
    c=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)
    case "$c" in
        *battery-hold.sh*) return 0 ;;
    esac
    return 1
}

# 单实例：确认 pid 文件里的进程确实是本看门狗，避免 PID 复用误判
if [ -f "$WD_PID" ]; then
    old=$(cat "$WD_PID" 2>/dev/null)
    if [ -n "$old" ] && [ -d "/proc/$old" ]; then
        c=$(tr '\0' ' ' < "/proc/$old/cmdline" 2>/dev/null)
        case "$c" in
            *battery-hold-watchdog*) exit 0 ;;
        esac
    fi
fi
echo $$ > "$WD_PID"

log "看门狗启动 pid=$$ 间隔=${INTERVAL}s"

while true; do
    if ! alive; then
        log "守护进程不在，重新拉起"
        if command -v setsid >/dev/null 2>&1; then
            setsid sh "$DAEMON" >/dev/null 2>&1 &
        else
            nohup sh "$DAEMON" >/dev/null 2>&1 &
        fi
        sleep 8
    fi
    sleep "$INTERVAL"
done