#!/system/bin/sh
###########################################################
#  rndis-ctl.sh  —  RNDIS 开关控制器
#  用法: rndis-ctl.sh on | off | status
###########################################################

CONF=/data/adb/usb-rndis.conf
LOG=/data/adb/usb-rndis.log

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') [ctl] $*" >> "$LOG"; }

# ---------- 读取配置 ----------
RESTORE_ON_UNPLUG=1
PREFER_IFACE=rndis
[ -f "$CONF" ] && . "$CONF"

# ---------- 探测 ----------
# UDC state 文件：真实反映 USB 是否被主机枚举配置
find_udc_state() {
    for f in /sys/class/udc/*/state; do
        [ -r "$f" ] && { echo "$f"; return 0; }
    done
    return 1
}

# configfs 中已注册的功能目录（Android 10 及以后主流方案）
cfg_funcs() {
    ls /config/usb_gadget/g1/functions 2>/dev/null
}

# 内核是否支持某个 USB 网络功能
has_func() {
    local name="$1" list
    list=$(cfg_funcs)
    [ -n "$list" ] && echo "$list" | grep -qx "$name" && return 0
    # 带实例后缀，如 rndis.gs0 / ncm.0
    [ -n "$list" ] && echo "$list" | grep -q "^${name}\." && return 0
    # 老式 android_usb 方案：功能列表在 sysfs 属性里
    [ -r /sys/class/android_usb/android0/functions ] && \
        grep -q "$name" /sys/class/android_usb/android0/functions 2>/dev/null && return 0
    return 1
}

# 候选功能顺序：优先项在前，其余按 rndis→ncm→ecm 兜底
# 注意：configfs 的 functions 列表只能当参考。部分 ROM（如高通机型）的 rndis
# 由 init 按需创建，列表里查不到但实际可用；反过来 ncm 可能建出网卡却没有人
# 给它配 IP。所以这里不按探测结果剔除候选，能不能用一律以「网卡是否拿到 IP」判定。
net_func_candidates() {
    local want
    for want in "$PREFER_IFACE" rndis ncm ecm; do
        [ -n "$want" ] && echo "$want"
    done | awk '!seen[$0]++'
}

# 首选功能（写 mark 用）
pick_net_func() {
    net_func_candidates | head -1
}

# 网卡是否已起来（有 IPv4 地址或 UP）
net_iface_up() {
    ip link show 2>/dev/null | grep -qE '^[0-9]+: (rndis0|usb0|ncm0)[^:]*: <[^>]*UP' && return 0
    ip addr show 2>/dev/null | grep -qE 'inet (192\.168\.42\.|10\.[0-9]+\.)' && return 0
    return 1
}

# 网卡设备是否已由内核创建
net_iface_exists() {
    local n
    for n in rndis0 usb0 ncm0; do
        [ -d "/sys/class/net/$n" ] && return 0
    done
    return 1
}

# 网卡是否真的拿到了 IPv4 地址（只有设备存在不算数：ncm 可能建出 DOWN 的 usb0）
net_iface_has_ip() {
    local n
    for n in rndis0 usb0 ncm0; do
        ip -4 addr show "$n" 2>/dev/null | grep -q "inet " && return 0
    done
    return 1
}

enable_ok() {
    net_iface_has_ip
}

# ---------- 开启 ----------
# 当前 USB 功能里是否已经有网络功能
cur_has_net() {
    case "$(getprop sys.usb.config 2>/dev/null)" in
        *rndis*|*ncm*|*ecm*) return 0 ;;
    esac
    return 1
}

# 功能与网卡是否都正常：属性里有网络功能，且 rndis0/usb0/ncm0 已经拿到 IP
net_healthy() {
    cur_has_net && net_iface_has_ip
}

# 重建：网卡对象可能已经消失，只改属性不会把它带回来，必须走 svc 让 init/netd 重新建
rebuild_func() {
    local func
    log "功能异常（config=$(getprop sys.usb.config)），逐个候选重建"

    for func in $(net_func_candidates); do
        if command -v svc >/dev/null 2>&1; then
            svc usb setFunctions "$func" >/dev/null 2>&1
            sleep 4
            if net_healthy; then
                log "成功：svc 重建为 $func，config=$(getprop sys.usb.config)"
                echo "$func" > /data/adb/usb-rndis.mark
                return 0
            fi
        fi

        # 兜底：先写属性让 init 重配 gadget，再补一次 svc 让 netd 把网卡建出来
        setprop sys.usb.config "$func,adb" 2>/dev/null
        setprop sys.usb.ffs.ready 1 2>/dev/null
        sleep 3
        if command -v svc >/dev/null 2>&1; then
            svc usb setFunctions "$func" >/dev/null 2>&1
            sleep 4
        fi
        if net_healthy; then
            log "成功：setprop+svc 重建为 $func，config=$(getprop sys.usb.config)"
            echo "$func" > /data/adb/usb-rndis.mark
            return 0
        fi

        log "$func 重建未成功（config=$(getprop sys.usb.config)），换下一个候选"
    done

    log "失败：所有候选功能均未恢复"
    return 1
}

do_on() {
    local func cfg
    # 属性和 IP 都在才叫正常；只剩其一（属性被改回 adb、或网卡建出来却没 IP）都算异常
    if net_healthy; then
        log "网卡已在工作，跳过开启"
        echo "$(pick_net_func)" > /data/adb/usb-rndis.mark
        return 0
    fi
    if cur_has_net || net_iface_exists; then
        rebuild_func && return 0
    fi

    log "准备开启，候选顺序: $(net_func_candidates | tr '\n' ' ')"

    # 方法 1：Android 11+ 官方 tethering 命令，会同时建网卡 + 起 NAT/DHCP
    if command -v cmd >/dev/null 2>&1; then
        cmd tethering start --usb >/dev/null 2>&1
        sleep 3
        if net_healthy; then
            log "成功：cmd tethering start --usb"
            echo "$(pick_net_func)" > /data/adb/usb-rndis.mark
            return 0
        fi
        log "cmd tethering 未生效，换下一种方式"
    fi

    # 方法 2/3：按候选顺序逐个试 svc，再兜底改 sys.usb.config
    for func in $(net_func_candidates); do
        if command -v svc >/dev/null 2>&1; then
            svc usb setFunctions "$func" >/dev/null 2>&1
            sleep 4
            if net_healthy; then
                log "成功：svc usb setFunctions $func"
                echo "$func" > /data/adb/usb-rndis.mark
                return 0
            fi
        fi

        # 兜底：直接改 sys.usb.config，由 init 的 usb 脚本重建 configfs
        cfg="$func"
        [ "$(getprop sys.usb.config | grep -c adb)" -gt 0 ] && cfg="$func,adb"
        setprop sys.usb.config "$cfg" 2>/dev/null
        setprop sys.usb.ffs.ready 1 2>/dev/null
        sleep 3
        if net_healthy; then
            log "成功：setprop sys.usb.config $cfg"
            echo "$func" > /data/adb/usb-rndis.mark
            return 0
        fi

        log "$func 未生效（config=$(getprop sys.usb.config)），换下一个候选"
    done

    log "失败：所有候选功能均未生效，可用 'rndis-ctl.sh status' 查看现场"
    return 1
}

# ---------- 关闭 ----------
do_off() {
    local func
    func=$(cat /data/adb/usb-rndis.mark 2>/dev/null)
    [ -z "$func" ] && func=$(pick_net_func)

    if command -v cmd >/dev/null 2>&1; then
        cmd tethering stop --usb >/dev/null 2>&1
    fi

    if [ "$RESTORE_ON_UNPLUG" = "1" ]; then
        # 恢复常规文件传输 + 调试
        if command -v svc >/dev/null 2>&1; then
            svc usb setFunctions mtp >/dev/null 2>&1
        fi
        setprop sys.usb.config mtp,adb 2>/dev/null
        log "已停止 RNDIS 并尝试恢复 mtp,adb"
    else
        log "已停止 RNDIS（RESTORE_ON_UNPLUG=0，保留当前 USB 模式）"
    fi

    rm -f /data/adb/usb-rndis.mark
    return 0
}

# ---------- 状态 ----------
do_status() {
    local udc funcs
    udc=$(find_udc_state)
    echo "== USB 状态 =="
    [ -n "$udc" ] && echo "UDC: $udc => $(cat "$udc" 2>/dev/null)"
    echo "sys.usb.config = $(getprop sys.usb.config)"
    echo "sys.usb.state  = $(getprop sys.usb.state)"
    echo
    echo "== 内核 USB 功能 =="
    funcs=$(cfg_funcs)
    if [ -n "$funcs" ]; then echo "$funcs"; else echo "(无 /config/usb_gadget/g1/functions)"; fi
    echo
    echo "== 网络功能判定 =="
    for f in rndis ncm ecm; do
        has_func "$f" && echo "$f: 支持" || echo "$f: 不支持"
    done
    echo
    echo "== 网卡 =="
    ip link show 2>/dev/null | grep -E 'rndis0|usb0|ncm0' || echo "(未发现 rndis0/usb0/ncm0)"
    ip addr show 2>/dev/null | grep -E 'inet 192\.168\.42' || true
    echo
    echo "== 当前标记 =="
    cat /data/adb/usb-rndis.mark 2>/dev/null || echo "(未开启)"
}

case "$1" in
    on)     do_on ;;
    off)    do_off ;;
    status) do_status ;;
    *)      echo "用法: $0 on|off|status" ;;
esac
