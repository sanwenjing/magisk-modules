#!/system/bin/sh
# captive-portal-off 守护进程
#
# 做的事只有一件：把 settings global 的 captive_portal_mode 置为 0，
# 让 NetworkMonitor 不再探测“这个网络能不能上网”，也就不会弹
# “此网络无法访问互联网，是否仍要连接”。
#
# 停用时（Magisk 禁用 / ENABLE=0）用 settings delete 还原成系统默认值，
# 不要写成 1：原值本来是 null，写成 1 等于永久覆盖系统默认行为。

CONF=/data/adb/captive-portal-off.conf
LOG=/data/adb/captive-portal-off.log
PIDF=/data/adb/captive-portal-off.pid
MDIR=${0%/*}/..

KEY=captive_portal_mode
WANT=0

load_conf() {
    [ -f "$CONF" ] && . "$CONF"
    [ -z "$ENABLE" ]   && ENABLE=1
    [ -z "$INTERVAL" ] && INTERVAL=30
    [ -z "$VERBOSE" ]  && VERBOSE=0
    return 0
}

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG"; }

# settings 服务可能还没起来，先等一会儿（最多 60 秒，之后照样继续重试）
wait_settings() {
    i=0
    while [ "$i" -lt 60 ]; do
        settings get global "$KEY" >/dev/null 2>&1 && return 0
        sleep 1
        i=$((i + 1))
    done
    return 1
}

apply() {
    v=$(settings get global "$KEY" 2>/dev/null)
    [ "$v" = "$WANT" ] && return 0
    # 注意：这里绝对不能写成 `settings put ... 2>>"$LOG"`。
    # settings 会经 system_server 执行，把 /data/adb 下的文件描述符传过去会被 SELinux 拒绝
    #（avc denied append，scontext=u:r:system_server:s0），整个 binder 事务失败，
    # 报 "Failure calling service settings: Failed transaction"。
    # 所以先把输出收进变量，再由 shell 自己写日志。
    out=$(settings put global "$KEY" "$WANT" 2>&1)
    if [ $? -eq 0 ]; then
        [ "$VERBOSE" = "1" ] && log "已设置 $KEY=$WANT（原值 ${v:-null}）"
        return 0
    fi
    log "设置 $KEY=$WANT 失败（原值 ${v:-null}）：$out"
    return 1
}

restore() {
    out=$(settings delete global "$KEY" 2>&1)
    log "已还原 $KEY（delete，回到系统默认）：$out"
}

cleanup() {
    log "收尾：$1"
    restore
    rm -f "$PIDF"
    exit 0
}

check_stop() {
    [ -f "$MDIR/disable" ] && cleanup "模块已在 Magisk 里被禁用"
    [ "$ENABLE" = "0" ] && cleanup "配置 ENABLE=0"
    return 0
}

load_conf

# 日志超过 64KB 清空
if [ -f "$LOG" ]; then
    sz=$(wc -c < "$LOG" 2>/dev/null)
    case "$sz" in
        ''|*[!0-9]*) ;;
        *) [ "$sz" -gt 65536 ] && : > "$LOG" ;;
    esac
fi

# 单实例：pid 文件里的进程必须确实是本脚本（重启后 PID 会被复用）
if [ -f "$PIDF" ]; then
    old=$(cat "$PIDF" 2>/dev/null)
    if [ -n "$old" ] && [ -d "/proc/$old" ]; then
        c=$(tr '\0' ' ' < "/proc/$old/cmdline" 2>/dev/null)
        case "$c" in
            *captive-portal-off.sh*) exit 0 ;;
        esac
    fi
fi
echo $$ > "$PIDF"

log "守护进程启动 pid=$$"
wait_settings || log "settings 服务迟迟未就绪，继续按间隔重试"

while true; do
    load_conf
    check_stop
    apply
    sleep "$INTERVAL"
done
