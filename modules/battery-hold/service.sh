#!/system/bin/sh
MODDIR=${0%/*}

[ -f /data/adb/battery-hold.conf ] && . /data/adb/battery-hold.conf
[ "$ENABLE" = "0" ] && exit 0

exec /system/bin/sh "$MODDIR/bin/battery-hold.sh" &
