#!/system/bin/sh
# my-module 守护进程（骨架）
#
# 四条硬性要求（见 docs/模块开发规范.md 第 4 节）：
#   1. pid 文件要校验 cmdline，不能只看 /proc/<pid>
#   2. 识别模块目录的 disable 标记和 conf 的 ENABLE=0，先收尾再退出
#   3. conf 每轮重读（load_conf）
#   4. 自己出错要能退出，别硬撑

CONF=/data/adb/my-module.conf
LOG=/data/adb/my-module.log
PIDF=/data/adb/my-module.pid
MDIR=${0%/*}/..          # 模块目录，用来识别 Magisk 的禁用标记

load_conf() {
    [ -f "$CONF" ] && . "$CONF"
    [ -z "$ENABLE" ]   && ENABLE=1
    [ -z "$INTERVAL" ] && INTERVAL=30
    return 0
}

load_conf

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG"; }

# 日志超过 64KB 清空
if [ -f "$LOG" ]; then
    sz=$(wc -c < "$LOG" 2>/dev/null)
    [ -n "$sz" ] && [ "$sz" -gt 65536 ] && : > "$LOG"
fi

# 单实例：pid 文件里的进程必须确实是本脚本（重启后 PID 会被复用）
if [ -f "$PIDF" ]; then
    old=$(cat "$PIDF" 2>/dev/null)
    if [ -n "$old" ] && [ -d "/proc/$old" ]; then
        c=$(tr '\0' ' ' < "/proc/$old/cmdline" 2>/dev/null)
        case "$c" in
            *my-module.sh*) exit 0 ;;
        esac
    fi
fi
echo $$ > "$PIDF"

# 收尾：把模块改过的状态还原，再退出
cleanup() {
    log "收尾：$1"
    # TODO: 还原动作，例如 svc power stayon false / dumpsys battery reset /
    #       svc usb setFunctions mtp,adb / 关热点 / 放开充电 / 关 OTG
    rm -f "$PIDF"
    exit 0
}

check_stop() {
    [ -f "$MDIR/disable" ] && cleanup "模块已在 Magisk 里被禁用"
    [ "$ENABLE" = "0" ] && cleanup "配置 ENABLE=0"
    return 0
}

log "守护进程启动 pid=$$"

while true; do
    load_conf
    check_stop

    # TODO: 每轮要做的事

    sleep "$INTERVAL"
done
