#!/system/bin/sh
MODDIR=${0%/*}

[ -f /data/adb/auto-hotspot.conf ] && . /data/adb/auto-hotspot.conf
[ "$ENABLE" = "0" ] && exit 0

exec /system/bin/sh "$MODDIR/bin/auto-hotspot.sh" &
