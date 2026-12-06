#!/system/bin/sh
# 移除模块：停掉守护进程、清锁，并关掉 OTG 供电
PIDF=/data/adb/otg-power.pid
# 先停看门狗，否则它会把刚停掉的守护进程又拉起来
WDP=/data/adb/otg-power.wd.pid
wp=$(cat "$WDP" 2>/dev/null)
if [ -n "$wp" ] && [ -d "/proc/$wp" ]; then
    wc=$(tr '\0' ' ' < "/proc/$wp/cmdline" 2>/dev/null)
    case "$wc" in
        *otg-power-watchdog*) kill "$wp" 2>/dev/null ;;
    esac
fi
rm -f "$WDP"

p=$(cat "$PIDF" 2>/dev/null)
if [ -n "$p" ] && [ -d "/proc/$p" ]; then
    c=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)
    case "$c" in
        *otg-power*) kill "$p" 2>/dev/null ;;
    esac
fi
rm -f "$PIDF"

for f in /sys/class/power_supply/usb/otg_switch /sys/class/power_supply/battery/otg_switch \
         /sys/class/power_supply/usb/otg_enable /sys/class/power_supply/usb/usb_otg \
         /sys/devices/virtual/power_supply/usb/otg_switch; do
    [ -w "$f" ] && echo 0 > "$f" 2>/dev/null
done
f=/sys/class/qcom-smb/otg/disable
[ -w "$f" ] && echo 1 > "$f" 2>/dev/null

exit 0