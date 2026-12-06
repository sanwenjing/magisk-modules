#!/system/bin/sh
# late_start service：开机后确认蓝牙确实起来了，没起来就自己开
#
# 真机实测（Redmi Note 9 Pro / MIUI 14 / Android 12）：
#   1. `cmd bluetooth_manager` 是空实现，只有 `svc bluetooth enable` 可用。
#   2. 开机早期 BluetoothManagerService 还在初始化，这时 enable 会被静默忽略，
#      所以要等 sys.boot_completed=1 再动手，并且多试几次。
#   3. 真正的拦路虎是 MIUI 的"刚关过就别马上开"节流：它把每次开关记在
#      Settings.Global.ENABLE_BLUETOOTH_RECORD 里，最近 10 分钟内出现过"关闭蓝牙"
#      就直接拒绝 enable。而系统每次关机都会自己写一条"关闭蓝牙"，所以每次开机
#      都被节流挡住——这正是"开机蓝牙起不来"的原因。清掉这条记录后 enable 立刻生效。
#   4. 屏幕熄着时蓝牙栈有时根本不被拉起，必要时短暂唤醒屏幕再试，完事再熄屏。
#
# 只在「系统记录为应该开（bluetooth_on=1）但实际没开」时才动手；
# 上次本来就是关的就不管，尊重你的选择。
MODDIR=${0%/*}
CONF=/data/adb/bt-auto-on.conf
LOG=/data/adb/bt-auto-on.log

[ -f "$CONF" ] && . "$CONF"

[ -z "$ENABLE" ] && ENABLE=1
[ -z "$WAIT" ] && WAIT=30
[ -z "$TIMEOUT" ] && TIMEOUT=300
[ -z "$CLEAR_RECORD" ] && CLEAR_RECORD=1
[ -z "$WAKE_SCREEN" ] && WAKE_SCREEN=1

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG"; }

[ "$ENABLE" = "0" ] && exit 0

# 日志超过 64KB 就清空，避免无限增长
if [ -f "$LOG" ]; then
    sz=$(wc -c < "$LOG" 2>/dev/null)
    [ -n "$sz" ] && [ "$sz" -gt 65536 ] && : > "$LOG"
fi

# 取 dumpsys 里第一处 "state: XXX"（后面设备列表里的 state 不算）
bt_state() {
    dumpsys bluetooth_manager 2>/dev/null | sed -n 's/^[[:space:]]*state:[[:space:]]*\([A-Z_]*\).*/\1/p' | head -1
}

screen_asleep() {
    dumpsys window 2>/dev/null | grep -m1 'mAwake=' | grep -q 'mAwake=false'
}

sleep "$WAIT"

# 等系统开机完成（没完成时蓝牙服务还没定型，查了也没用）
i=0
while [ "$(getprop sys.boot_completed)" != "1" ]; do
    i=$((i + 2))
    if [ $i -ge 180 ]; then
        log "开机 180 秒仍未完成（sys.boot_completed=$(getprop sys.boot_completed)），放弃本次"
        exit 1
    fi
    sleep 2
done

# 等蓝牙服务响应
i=0
while [ -z "$(bt_state)" ]; do
    i=$((i + 2))
    if [ $i -ge 60 ]; then
        log "蓝牙服务 60 秒内未就绪，放弃本次"
        exit 1
    fi
    sleep 2
done

st=$(bt_state)
log "开机检查：state=$st，bluetooth_on=$(settings get global bluetooth_on)"

if [ "$st" = "ON" ]; then
    log "蓝牙已自动开启，无需处理"
    exit 0
fi

# 上次是关的，就别自作主张开
if [ "$(settings get global bluetooth_on)" != "1" ]; then
    log "系统记录为关闭（bluetooth_on != 1），按你的意图保持关闭"
    exit 0
fi

# 清掉 MIUI 的开关记录，解除"刚关过不能马上开"的节流
if [ "$CLEAR_RECORD" = "1" ]; then
    rec=$(settings get global ENABLE_BLUETOOTH_RECORD)
    case "$rec" in
        *关闭蓝牙*)
            settings put global ENABLE_BLUETOOTH_RECORD "" 2>/dev/null
            log "已清空 MIUI 开关记录（解除节流）"
            ;;
    esac
fi

woke=0
elapsed=0
tries=0
while [ "$elapsed" -le "$TIMEOUT" ]; do
    st=$(bt_state)
    case "$st" in
        ON)
            log "已开启蓝牙（第 $tries 次尝试，用时 ${elapsed}s）"
            break
            ;;
        TURNING_ON|TURNING_OFF)
            # 正在切，别插队，等它自己走完
            ;;
        *)
            # 试了几次都不奏效，而且屏幕是熄的：先把屏幕唤醒，蓝牙栈才会被拉起来
            if [ "$WAKE_SCREEN" = "1" ] && [ "$woke" = "0" ] && [ "$tries" -ge 3 ] && screen_asleep; then
                log "已试 $tries 次仍未生效且屏幕处于熄灭，唤醒屏幕后重试"
                input keyevent 224 2>/dev/null
                woke=1
                sleep 3
            fi
            svc bluetooth enable 2>/dev/null
            tries=$((tries + 1))
            ;;
    esac
    sleep 10
    elapsed=$((elapsed + 10))
done

# 是我们唤醒的，就把它重新熄掉，别让屏幕亮着耗电
if [ "$woke" = "1" ] && [ "$(bt_state)" = "ON" ]; then
    input keyevent 26 2>/dev/null
    log "已恢复熄屏"
fi

st=$(bt_state)
if [ "$st" = "ON" ]; then
    exit 0
fi

log "失败：${TIMEOUT} 秒内（共 $tries 次尝试）未能开启蓝牙，最后 state=$st"
exit 1
