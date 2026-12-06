#!/system/bin/sh
SKIPUNZIP=0

ui_print "- OTG 供电模块"

if [ -f /data/adb/otg-power.conf ]; then
  ui_print "- 保留已有配置 /data/adb/otg-power.conf"
else
  cp -f "$MODPATH/otg-power.conf.sample" /data/adb/otg-power.conf
  ui_print "- 已生成配置 /data/adb/otg-power.conf"
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/customize.sh" 0 0 0755
set_perm_recursive "$MODPATH/bin" 0 0 0755 0755

rm -f /data/adb/otg-power.pid

ui_print "- 重启后自动打开 OTG 供电并保持"
