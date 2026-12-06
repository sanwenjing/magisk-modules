#!/system/bin/sh
# charge-limit daemon
# Stops charging when capacity >= UPPER, resumes when capacity <= LOWER.
# Configuration: /data/adb/charge-limit.conf

CONF=/data/adb/charge-limit.conf
LOG=/data/adb/charge-limit.log
PIDF=/data/adb/charge-limit.pid
CAP=/sys/class/power_supply/battery/capacity
STAT=/sys/class/power_supply/battery/status
MDIR=${0%/*}/..          # 模块目录，用来识别 Magisk 的禁用标记

load_conf() {
    [ -f "$CONF" ] && . "$CONF"
    [ -z "$ENABLE" ]   && ENABLE=1
    [ -z "$UPPER" ]    && UPPER=80
    [ -z "$LOWER" ]    && LOWER=75
    [ -z "$INTERVAL" ] && INTERVAL=30
    [ -z "$CONTROL" ]  && CONTROL=auto
    return 0
}

load_conf


log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG"
}

# keep the log from growing forever
if [ -f "$LOG" ]; then
    sz=$(wc -c < "$LOG" 2>/dev/null)
    [ -n "$sz" ] && [ "$sz" -gt 262144 ] && : > "$LOG"
fi

# single instance guard
if [ -f "$PIDF" ]; then
    old=$(cat "$PIDF" 2>/dev/null)
    if [ -n "$old" ] && [ -d "/proc/$old" ]; then
        # 重启后 PID 会被别的进程复用，必须确认命令行是本脚本才算存活
        oldcmd=$(tr '\0' ' ' < "/proc/$old/cmdline" 2>/dev/null)
        case "$oldcmd" in
            *charge-limit*) exit 0 ;;
            *) log "pid=$old 已被其他进程占用（$oldcmd），清理旧锁" ;;
        esac
    fi
fi
echo $$ > "$PIDF"

# wait for boot to finish (max 6 min)
i=0
while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ] && [ $i -lt 180 ]; do
    sleep 2
    i=$((i + 1))
done

# wait for the battery node
i=0
while [ ! -r "$CAP" ] && [ $i -lt 30 ]; do
    sleep 2
    i=$((i + 1))
done
if [ ! -r "$CAP" ]; then
    log "battery capacity node not readable, exit"
    rm -f "$PIDF"
    exit 1
fi

find_ctrl() {
    if [ -n "$CONTROL" ] && [ "$CONTROL" != "auto" ]; then
        if [ -w "$CONTROL" ]; then
            echo "$CONTROL"
        else
            echo ""
        fi
        return
    fi
    for p in \
        /sys/class/power_supply/battery/charge_control_limit \
        /sys/class/power_supply/battery/battery_charging_enabled \
        /sys/class/power_supply/battery/charging_enabled \
        /sys/class/power_supply/battery/input_suspend \
        /sys/class/power_supply/battery/chg_disable \
        /sys/class/power_supply/battery/store_mode \
        /sys/class/qcom-smb/charge_disable ; do
        if [ -w "$p" ]; then
            echo "$p"
            return
        fi
    done
    echo ""
}

# stop|start  ->  write the proper value for the node we found
write_ctrl() {
    p="$1"
    a="$2"
    case "$p" in
        *charge_control_limit)
            if [ "$a" = "stop" ]; then echo "$UPPER" > "$p"; else echo 100 > "$p"; fi
            ;;
        *chg_disable|*store_mode|*charge_disable)
            if [ "$a" = "stop" ]; then echo 1 > "$p"; else echo 0 > "$p"; fi
            ;;
        *)
            if [ "$a" = "stop" ]; then echo 0 > "$p"; else echo 1 > "$p"; fi
            ;;
    esac
}

has_online=0
for f in /sys/class/power_supply/*/online; do
    [ -e "$f" ] && has_online=1
done

plugged() {
    if [ "$has_online" = "0" ]; then
        return 0
    fi
    for f in /sys/class/power_supply/*/online; do
        [ "$(cat "$f" 2>/dev/null)" = "1" ] && return 0
    done
    return 1
}

CTRL=$(find_ctrl)
if [ -z "$CTRL" ]; then
    log "no writable charge control node found; set CONTROL= in $CONF manually"
    rm -f "$PIDF"
    exit 1
fi

log "started, upper=$UPPER lower=$LOWER interval=$INTERVAL ctrl=$CTRL"
# do not write UPPER here: on boolean nodes that would push "80" into a 0/1 switch
write_ctrl "$CTRL" start 2>/dev/null

goal=start
applied=""
round=0

# 模块被禁用 / 配置 ENABLE=0：放开充电并退出，别把机器留在“停充”状态
shutdown() {
    log "收尾：$1 -> 放开充电并退出"
    write_ctrl "$CTRL" start 2>/dev/null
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
    cap=$(cat "$CAP" 2>/dev/null)
    st=$(cat "$STAT" 2>/dev/null)
    round=$((round + 1))

    if [ -n "$cap" ]; then
        if ! plugged; then
            # unplugged: forget the pause, a fresh plug should charge normally
            goal=start
        elif [ "$cap" -ge "$UPPER" ]; then
            goal=stop
        elif [ "$cap" -le "$LOWER" ]; then
            goal=start
        fi

        # write on state change, and re-assert every 10 rounds in case the ROM resets it
        if [ "$goal" != "$applied" ] || [ $((round % 10)) -eq 1 ]; then
            write_ctrl "$CTRL" "$goal"
            if [ "$goal" != "$applied" ]; then
                if [ "$goal" = "stop" ]; then
                    log "capacity=${cap}% status=$st >= $UPPER -> charging paused"
                else
                    log "capacity=${cap}% status=$st -> charging allowed"
                fi
            fi
            applied=$goal
        fi
    fi

    sleep "$INTERVAL"
done
