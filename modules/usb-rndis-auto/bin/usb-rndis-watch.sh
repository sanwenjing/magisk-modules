#!/system/bin/sh
###########################################################
#  usb-rndis-watch.sh  —  监听 USB 插拔，自动开关 RNDIS
###########################################################

LOG=/data/adb/usb-rndis.log
MARK=/data/adb/usb-rndis.mark
CONF=/data/adb/usb-rndis.conf
SELF="${0%/*}"
MDIR=$SELF/..            # 模块目录，用来识别 Magisk 的禁用标记
CTL=/data/adb/usb-rndis/ctl.sh
[ -f "$CTL" ] || CTL="$SELF/rndis-ctl.sh"

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') [watch] $*" >> "$LOG"; }

# ---------- 单实例锁 ----------
# 注意：重启后 PID 会重新分配，旧的 pid 文件可能指向别的进程，
# 所以不能只看 /proc/$pid 是否存在，还要确认命令行确实是本脚本。
LOCK=/data/adb/usb-rndis/watch.pid
if [ -f "$LOCK" ]; then
    oldpid=$(cat "$LOCK" 2>/dev/null)
    if [ -n "$oldpid" ] && [ -d "/proc/$oldpid" ]; then
        oldcmd=$(tr '\0' ' ' < "/proc/$oldpid/cmdline" 2>/dev/null)
        case "$oldcmd" in
            *usb-rndis-watch*|*usb-rndis/watch.sh*)
                log "已有实例在运行 (pid=$oldpid)，退出"
                exit 0
                ;;
            *)
                log "pid=$oldpid 已被其他进程占用（$oldcmd），清理旧锁"
                ;;
        esac
    fi
fi
echo $$ > "$LOCK"

# ---------- 配置 ----------
POLL_INTERVAL=2
DETACH_SECONDS=15
AUTO_ON=1
REASSERT=10
ENABLE=1

load_conf() {
    [ -f "$CONF" ] && . "$CONF"
    [ -z "$ENABLE" ]         && ENABLE=1
    [ -z "$POLL_INTERVAL" ]  && POLL_INTERVAL=2
    [ -z "$DETACH_SECONDS" ] && DETACH_SECONDS=15
    [ -z "$AUTO_ON" ]        && AUTO_ON=1
    [ -z "$REASSERT" ]       && REASSERT=10
    return 0
}

load_conf

# ---------- USB 状态源 ----------
UDC_STATE=""
for f in /sys/class/udc/*/state; do
    [ -r "$f" ] && UDC_STATE="$f" && break
done

PS_ONLINE=""
for f in /sys/class/power_supply/usb/online /sys/class/power_supply/*/online; do
    [ -r "$f" ] && PS_ONLINE="$f" && break
done

read_state() {
    if [ -n "$UDC_STATE" ]; then
        cat "$UDC_STATE" 2>/dev/null
    elif [ -n "$PS_ONLINE" ]; then
        if [ "$(cat "$PS_ONLINE" 2>/dev/null)" = "1" ]; then
            echo configured
        else
            echo "not attached"
        fi
    else
        echo unknown
    fi
}

log "启动，状态源: ${UDC_STATE:-${PS_ONLINE:-无}}，AUTO_ON=$AUTO_ON"
[ "$AUTO_ON" = "1" ] || log "AUTO_ON=0：只记录日志，不自动开启"

last_state=""
detach_ticks=0
fail_count=0
last_assert=0
detach_limit=$((DETACH_SECONDS / POLL_INTERVAL))
[ $detach_limit -lt 1 ] && detach_limit=1

# 已经连着的时候，系统仍可能把 USB 功能改回 adb/mtp（切 USB 模式、某些 ROM 重新配置），
# 或者把 rndis0 网卡直接拆掉，这时不能只靠“上电沿”触发，得周期性检查一遍。
iface_exists() {
    for n in rndis0 usb0 ncm0; do
        [ -d "/sys/class/net/$n" ] && return 0
    done
    return 1
}

assert_rndis() {
    [ "$AUTO_ON" = "1" ] || return 0
    now=$(date +%s 2>/dev/null)
    [ -z "$now" ] && return 0
    [ $((now - last_assert)) -lt "$REASSERT" ] && return 0
    last_assert=$now

    cfg=$(getprop sys.usb.config 2>/dev/null)
    case "$cfg" in
        *rndis*|*ncm*|*ecm*)
            iface_exists && return 0
            log "USB 功能是 '$cfg' 但网卡不在，重新拉起"
            ;;
        *)
            log "已连接但 USB 功能是 '$cfg'，重新开启 RNDIS"
            ;;
    esac
    sh "$CTL" on
    sleep 3
}

# 模块被禁用 / 配置 ENABLE=0：把 USB 功能切回普通模式并退出
shutdown() {
    log "收尾：$1 -> 恢复 USB 功能为 mtp,adb 并退出"
    /system/bin/svc usb setFunctions mtp,adb >/dev/null 2>&1
    rm -f "$LOCK"
    exit 0
}

check_stop() {
    [ -f "$MDIR/disable" ] && shutdown "模块已在 Magisk 里被禁用"
    [ "$ENABLE" = "0" ] && shutdown "配置 ENABLE=0"
    return 0
}

while true; do
    load_conf
    detach_limit=$((DETACH_SECONDS / POLL_INTERVAL))
    [ $detach_limit -lt 1 ] && detach_limit=1
    check_stop
    st=$(read_state)

    if [ "$st" = "configured" ]; then
        # 主机已完成枚举并下发配置 → 真的插在电脑/主机上（充电器通常停在 powered / not attached）
        detach_ticks=0
        if [ "$last_state" != "connected" ]; then
            last_state="connected"
            if [ "$AUTO_ON" = "1" ]; then
                log "检测到 USB 已连接 (state=$st)，开始开启 RNDIS"
                if sh "$CTL" on; then
                    fail_count=0
                else
                    fail_count=$((fail_count + 1))
                    log "开启失败（第 $fail_count 次）"
                    # 失败后允许下轮重试，最多 3 次，避免死循环刷日志
                    [ "$fail_count" -lt 3 ] && last_state="retry"
                fi
                sleep 4   # 冷却：让切换功能引起的重新枚举稳定
            fi
        else
            assert_rndis
            sleep 4
        fi
    else
        if [ "$last_state" = "connected" ]; then
            detach_ticks=$((detach_ticks + 1))
            if [ "$detach_ticks" -ge "$detach_limit" ]; then
                log "USB 已断开 (state=$st)"
                [ -f "$MARK" ] && sh "$CTL" off
                last_state="disconnected"
                detach_ticks=0
                fail_count=0
            fi
        else
            last_state="disconnected"
            detach_ticks=0
        fi
    fi

    sleep "$POLL_INTERVAL"
done
