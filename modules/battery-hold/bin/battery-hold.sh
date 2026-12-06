#!/system/bin/sh
# battery-hold: keep the reported battery level/status pinned.
# For phones running on a fake/dummy battery where the real fuel gauge is gone
# and the reported level keeps dropping until the system shuts down.

CONF=/data/adb/battery-hold.conf
LOG=/data/adb/battery-hold.log
PIDF=/data/adb/battery-hold.pid
MDIR=${0%/*}/..          # 模块目录，用来识别 Magisk 的禁用标记

load_conf() {
    [ -f "$CONF" ] && . "$CONF"
    [ -z "$ENABLE" ]      && ENABLE=1
    [ -z "$LEVEL" ]       && LEVEL=100
    [ -z "$STATUS" ]      && STATUS=2
    [ -z "$INTERVAL" ]    && INTERVAL=30
    [ -z "$SET_AC" ]      && SET_AC=0
    [ -z "$SET_PRESENT" ] && SET_PRESENT=1
    [ -z "$SET_TEMP" ]    && SET_TEMP=0
    return 0
}

load_conf


log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG"
}

if [ -f "$LOG" ]; then
    sz=$(wc -c < "$LOG" 2>/dev/null)
    [ -n "$sz" ] && [ "$sz" -gt 131072 ] && : > "$LOG"
fi

if [ -f "$PIDF" ]; then
    old=$(cat "$PIDF" 2>/dev/null)
    if [ -n "$old" ] && [ -d "/proc/$old" ]; then
        # 重启后 PID 会被别的进程复用，必须确认命令行是本脚本才算存活
        oldcmd=$(tr '\0' ' ' < "/proc/$old/cmdline" 2>/dev/null)
        case "$oldcmd" in
            *battery-hold*) exit 0 ;;
            *) log "pid=$old 已被其他进程占用（$oldcmd），清理旧锁" ;;
        esac
    fi
fi
echo $$ > "$PIDF"

# prefer the official shell command, fall back to dumpsys
CMDMODE=""

apply_once() {
    if [ "$CMDMODE" != "dumpsys" ]; then
        if /system/bin/cmd battery set level "$LEVEL" >/dev/null 2>&1; then
            CMDMODE=cmd
            /system/bin/cmd battery set status "$STATUS" >/dev/null 2>&1
            [ "$SET_PRESENT" = "1" ] && /system/bin/cmd battery set present 1 >/dev/null 2>&1
            [ "$SET_AC" = "1" ]      && /system/bin/cmd battery set ac 1 >/dev/null 2>&1
            [ "$SET_TEMP" != "0" ]   && /system/bin/cmd battery set temp "$SET_TEMP" >/dev/null 2>&1
            return 0
        fi
        CMDMODE=dumpsys
    fi

    if /system/bin/dumpsys battery set level "$LEVEL" >/dev/null 2>&1; then
        /system/bin/dumpsys battery set status "$STATUS" >/dev/null 2>&1
        [ "$SET_PRESENT" = "1" ] && /system/bin/dumpsys battery set present 1 >/dev/null 2>&1
        [ "$SET_AC" = "1" ]      && /system/bin/dumpsys battery set ac 1 >/dev/null 2>&1
        [ "$SET_TEMP" != "0" ]   && /system/bin/dumpsys battery set temp "$SET_TEMP" >/dev/null 2>&1
        return 0
    fi
    return 1
}

# retry quickly at startup: the system may shut down as soon as level hits 0
i=0
until apply_once; do
    i=$((i + 1))
    if [ $i -ge 60 ]; then
        log "cannot set battery level via cmd or dumpsys, giving up"
        rm -f "$PIDF"
        exit 1
    fi
    sleep 5
done

cur=$(/system/bin/dumpsys battery 2>/dev/null | grep -m1 'level:' | tr -dc '0-9')
log "applied via $CMDMODE, level=$LEVEL status=$STATUS, dumpsys reports level=${cur:-?}"

last=""
# 模块被禁用 / 配置 ENABLE=0：把电池上报恢复成真实值并退出
shutdown() {
    log "收尾：$1 -> 恢复电池上报并退出"
    /system/bin/cmd battery reset >/dev/null 2>&1 || /system/bin/dumpsys battery reset >/dev/null 2>&1
    rm -f "$PIDF"
    exit 0
}

check_stop() {
    [ -f "$MDIR/disable" ] && shutdown "模块已在 Magisk 里被禁用"
    [ "$ENABLE" = "0" ] && shutdown "配置 ENABLE=0"
    return 0
}

while true; do
    load_conf
    check_stop
    sleep "$INTERVAL"
    apply_once
    # re-assert quietly; only log when the reported level drifts away
    cur=$(/system/bin/dumpsys battery 2>/dev/null | grep -m1 'level:' | tr -dc '0-9')
    if [ -n "$cur" ] && [ "$cur" != "$LEVEL" ] && [ "$cur" != "$last" ]; then
        log "reported level drifted to $cur, re-applied $LEVEL"
        last=$cur
    fi
done
