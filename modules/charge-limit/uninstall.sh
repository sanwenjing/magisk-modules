#!/system/bin/sh
# 移除模块：停掉守护进程、清锁，并把充电控制恢复成“允许充电”
PIDF=/data/adb/charge-limit.pid
# 先停看门狗，否则它会把刚停掉的守护进程又拉起来
WDP=/data/adb/charge-limit.wd.pid
wp=$(cat "$WDP" 2>/dev/null)
if [ -n "$wp" ] && [ -d "/proc/$wp" ]; then
    wc=$(tr '\0' ' ' < "/proc/$wp/cmdline" 2>/dev/null)
    case "$wc" in
        *charge-limit-watchdog*) kill "$wp" 2>/dev/null ;;
    esac
fi
rm -f "$WDP"

p=$(cat "$PIDF" 2>/dev/null)
if [ -n "$p" ] && [ -d "/proc/$p" ]; then
    c=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)
    case "$c" in
        *charge-limit*) kill "$p" 2>/dev/null ;;
    esac
fi
rm -f "$PIDF"

B=/sys/class/power_supply/battery
recover() {
    [ -w "$1" ] || return 0
    case "$1" in
        *charge_control_limit) echo 100 > "$1" ;;
        *chg_disable|*store_mode|*charge_disable) echo 0 > "$1" ;;
        *) echo 1 > "$1" ;;
    esac
}
for f in "$B/charge_control_limit" "$B/battery_charging_enabled" \
         "$B/charging_enabled" "$B/input_suspend" "$B/chg_disable" \
         "$B/store_mode" /sys/class/qcom-smb/charge_disable; do
    recover "$f"
done

exit 0