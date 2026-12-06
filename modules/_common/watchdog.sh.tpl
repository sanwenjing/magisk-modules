#!/system/bin/sh
# 看门狗：__NAME__ 的守护进程被系统杀掉（低内存回收、手动 kill、崩溃）后自动拉起。
# 守护进程自己会在每轮循环里复查状态，这里只负责“它还活着”。
MODDIR=${0%/*}
MDIR="$MODDIR/.."           # bin/ 的上一级就是模块目录，用它判断模块是否被禁用
LOG=/data/adb/__NAME__.log
PIDF=/data/adb/__NAME__.pid
WD_PID=/data/adb/__NAME__.wd.pid
DAEMON="$MODDIR/__NAME__.sh"   # 本脚本就在 bin/ 里
CONF=/data/adb/__NAME__.conf
INTERVAL=20

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] [wd] $*" >> "$LOG"; }

# 配置里写了 ENABLE=0 就不该有人把守护进程拉回来
conf_disabled() {
    [ -f "$CONF" ] && . "$CONF" 2>/dev/null
    [ "$ENABLE" = "0" ] && return 0
    return 1
}

alive() {
    [ -f "$PIDF" ] || return 1
    p=$(cat "$PIDF" 2>/dev/null)
    [ -n "$p" ] && [ -d "/proc/$p" ] || return 1
    c=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)
    case "$c" in
        *__NAME__.sh*) return 0 ;;
    esac
    return 1
}

# 单实例：确认 pid 文件里的进程确实是本看门狗，避免 PID 复用误判
if [ -f "$WD_PID" ]; then
    old=$(cat "$WD_PID" 2>/dev/null)
    if [ -n "$old" ] && [ -d "/proc/$old" ]; then
        c=$(tr '\0' ' ' < "/proc/$old/cmdline" 2>/dev/null)
        case "$c" in
            *__NAME__-watchdog*) exit 0 ;;
        esac
    fi
fi
echo $$ > "$WD_PID"

log "看门狗启动 pid=$$ 间隔=${INTERVAL}s"

while true; do
    # 模块在 Magisk 里被禁用/正在卸载，或配置里 ENABLE=0：不再拉起守护进程
    if [ -f "$MDIR/disable" ]; then
        log "模块已在 Magisk 里被禁用（或正在卸载），看门狗退出"
        rm -f "$WD_PID"
        exit 0
    fi
    if conf_disabled; then
        log "配置 ENABLE=0，看门狗退出"
        rm -f "$WD_PID"
        exit 0
    fi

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