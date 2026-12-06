#!/system/bin/sh
# 电视模式守护进程
#   窗口内：亮屏 + 解无密码锁屏 + 拉起目标 App，必要时（REASSERT）纠正跑偏
#   窗口结束：force-stop 掉 App + 熄屏
#   窗口外：什么都不做
MODDIR=${0%/*}
MDIR="$MODDIR/.."        # 模块目录，用来识别 Magisk 的禁用标记
CONF=/data/adb/tv-mode.conf
LOG=/data/adb/tv-mode.log
PIDF=/data/adb/tv-mode.pid
MARK=/data/adb/tv-mode.active

load_conf() {
    [ -f "$CONF" ] && . "$CONF"
    [ -z "$ENABLE" ] && ENABLE=1
    [ -z "$START" ] && START=18:00
    [ -z "$END" ] && END=21:30
    [ -z "$REASSERT" ] && REASSERT=600
    [ -z "$KEEP_AWAKE" ] && KEEP_AWAKE=1
    [ -z "$WAKE_ON_ASLEEP" ] && WAKE_ON_ASLEEP=1
    [ -z "$SLEEP_ON_END" ] && SLEEP_ON_END=1
    return 0
}

load_conf

INTERVAL=30

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG"; }

# ---- 单实例：pid 文件里的进程必须确实是本脚本（status 子命令跳过）----
if [ "$1" != "status" ] && [ -f "$PIDF" ]; then
    old=$(cat "$PIDF" 2>/dev/null)
    if [ -n "$old" ] && [ -d "/proc/$old" ]; then
        c=$(tr '\0' ' ' < "/proc/$old/cmdline" 2>/dev/null)
        case "$c" in
            *tv-mode.sh*) exit 0 ;;
        esac
    fi
fi
[ "$1" = "status" ] || echo $$ > "$PIDF"

# 日志超过 64KB 清空
if [ -f "$LOG" ]; then
    sz=$(wc -c < "$LOG" 2>/dev/null)
    [ -n "$sz" ] && [ "$sz" -gt 65536 ] && : > "$LOG"
fi

# ---- 取状态 ----
wakefulness() {
    dumpsys power 2>/dev/null | sed -n 's/.*mWakefulness=\([A-Za-z]*\).*/\1/p' | head -1
}

fg_pkg() {
    local comp
    comp=$(dumpsys activity activities 2>/dev/null \
        | grep -m1 -E 'topResumedActivity=|mResumedActivity=' \
        | grep -oE '[A-Za-z0-9_.]+/[A-Za-z0-9_.$]+' | head -1)
    [ -z "$comp" ] && comp=$(dumpsys window 2>/dev/null \
        | sed -n 's/.*mCurrentFocus=Window{[^}]* [^ ]* \([A-Za-z0-9_.]*\)\/.*/\1/p' | head -1)
    echo "${comp%%/*}"
}

in_window() {
    now=$(date +%H:%M)
    # HH:MM 定长字符串，可直接比较；不支持跨零点（配置里也写死了）
    [ "$now" \> "$START" -o "$now" = "$START" ] && [ "$now" \< "$END" ]
}

# ---- 动作 ----
wake_screen() {
    input keyevent 224 2>/dev/null
    sleep 1
    cmd window dismiss-keyguard 2>/dev/null
}

start_app() {
    local comp
    if [ -n "$ACTIVITY" ]; then
        am start -n "$ACTIVITY" >/dev/null 2>&1
    else
        comp=$(cmd package resolve-activity --brief -c android.intent.category.LAUNCHER "$PKG" 2>/dev/null | tail -1)
        case "$comp" in
            */*) am start -n "$comp" >/dev/null 2>&1 ;;
        esac
    fi
    sleep 3
    # 兜底：am 被系统拦下时换 monkey 走 LAUNCHER 入口
    if [ "$(fg_pkg)" != "$PKG" ]; then
        monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
        sleep 2
    fi
    [ "$(fg_pkg)" = "$PKG" ] && return 0
    return 1
}

stop_app() {
    am force-stop "$PKG" >/dev/null 2>&1
}

sleep_screen() {
    input keyevent 26 2>/dev/null
}

apply_brightness() {
    [ -n "$BRIGHTNESS" ] || return 0
    settings put system screen_brightness_mode 0 2>/dev/null
    settings put system screen_brightness "$BRIGHTNESS" 2>/dev/null
}

set_stayon() {
    [ "$KEEP_AWAKE" = "1" ] || return 0
    svc power stayon "$1" >/dev/null 2>&1
}

# ---- 状态查询（给 tv-mode.sh status 用）----
if [ "$1" = "status" ]; then
    echo "== 电视模式 =="
    echo "时间窗口 : $START - $END   现在 $(date +%H:%M)   在窗口内: $(in_window && echo yes || echo no)"
    echo "目标 App : $PKG"
    echo "屏幕     : $(wakefulness)"
    echo "前台     : $(fg_pkg)"
    echo "标记     : $(cat "$MARK" 2>/dev/null || echo '(无)')"
    echo "==== 最近日志 ===="
    tail -8 "$LOG" 2>/dev/null
    exit 0
fi

log "守护进程启动 pid=$$ 窗口=$START-$END App=$PKG"
last_fix=0

while true; do
    # 每轮重读配置，改了 conf 立即生效
    load_conf

    # 开机没完成之前不折腾
    if [ "$(getprop sys.boot_completed)" != "1" ]; then
        sleep 10
        continue
    fi

    # 在 Magisk 里被禁用 / 配置 ENABLE=0：收尾后彻底退出（不要空转）
    if [ -f "$MDIR/disable" ] || [ "$ENABLE" = "0" ]; then
        if [ -f "$MDIR/disable" ]; then
            why="模块已在 Magisk 里被禁用（或正在卸载）"
        else
            why="配置 ENABLE=0"
        fi
        if [ -f "$MARK" ]; then
            log "收尾：$why -> 停 App + 熄屏"
            stop_app
            [ "$SLEEP_ON_END" = "1" ] && sleep_screen
            set_stayon false
            rm -f "$MARK"
        else
            log "收尾：$why -> 退出（当前不在窗口内，无需停 App）"
            set_stayon false
        fi
        rm -f "$PIDF"
        exit 0
    fi

    if in_window; then
        if [ ! -f "$MARK" ]; then
            log "进入窗口（$START-$END），准备拉起 $PKG"
            echo 1 > "$MARK"
            set_stayon true
            apply_brightness
            last_fix=0
        fi

        st=$(wakefulness)
        if [ "$st" != "Awake" ]; then
            if [ "$WAKE_ON_ASLEEP" = "1" ]; then
                log "屏幕状态=$st，唤醒"
                wake_screen
            else
                sleep "$INTERVAL"
                continue
            fi
        fi

        cur=$(fg_pkg)
        if [ "$cur" != "$PKG" ]; then
            # REASSERT=0 表示只在刚进窗口时拉一次，不纠正
            need=0
            [ "$last_fix" -eq 0 ] && need=1
            if [ "$REASSERT" -gt 0 ]; then
                now_s=$(date +%s)
                [ $((now_s - last_fix)) -ge "$REASSERT" ] && need=1
            fi
            if [ "$need" = "1" ]; then
                log "前台是 ${cur:-未知}，拉起 $PKG"
                if start_app; then
                    log "已在前台：$PKG"
                else
                    log "拉起失败，下轮再试"
                fi
                last_fix=$(date +%s)
            fi
        fi
    else
        if [ -f "$MARK" ]; then
            log "窗口结束，停掉 App 并熄屏"
            stop_app
            [ "$SLEEP_ON_END" = "1" ] && sleep_screen
            set_stayon false
            rm -f "$MARK"
        fi
    fi

    sleep "$INTERVAL"
done
