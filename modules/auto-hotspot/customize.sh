#!/system/bin/sh
SKIPUNZIP=0

ui_print "- 自动开热点模块"

if [ -f /data/adb/auto-hotspot.conf ]; then
  ui_print "- 保留已有配置 /data/adb/auto-hotspot.conf"
else
  cp -f "$MODPATH/auto-hotspot.conf.sample" /data/adb/auto-hotspot.conf
  ui_print "- 已生成配置 /data/adb/auto-hotspot.conf"
  ui_print "- 默认 SSID=Phone-AP 密码=12345678，请按需修改"
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/customize.sh" 0 0 0755
set_perm_recursive "$MODPATH/bin" 0 0 0755 0755

rm -f /data/adb/auto-hotspot.pid

ui_print "- 重启后开机自动开热点，插充电器也会自动开"
