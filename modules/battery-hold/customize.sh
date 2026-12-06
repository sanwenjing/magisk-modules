#!/system/bin/sh
SKIPUNZIP=0

ui_print "- 电量保持模块"

if [ -f /data/adb/battery-hold.conf ]; then
  ui_print "- 保留已有配置 /data/adb/battery-hold.conf"
else
  cp -f "$MODPATH/battery-hold.conf.sample" /data/adb/battery-hold.conf
  ui_print "- 已生成配置 /data/adb/battery-hold.conf"
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/customize.sh" 0 0 0755
set_perm_recursive "$MODPATH/bin" 0 0 0755 0755

rm -f /data/adb/battery-hold.pid

ui_print "- 开机后把电量钉在配置值，防止假电池一路掉电关机"
