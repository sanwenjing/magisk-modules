#!/system/bin/sh
# late_start service stage
MODDIR=${0%/*}

[ -f /data/adb/charge-limit.conf ] && . /data/adb/charge-limit.conf
[ "$ENABLE" = "0" ] && exit 0

exec /system/bin/sh "$MODDIR/bin/charge-limit.sh" &
