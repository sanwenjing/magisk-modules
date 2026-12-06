#!/system/bin/sh
MODDIR=${0%/*}

[ -f /data/adb/otg-power.conf ] && . /data/adb/otg-power.conf
[ "$ENABLE" = "0" ] && exit 0

exec /system/bin/sh "$MODDIR/bin/otg-power.sh" &
