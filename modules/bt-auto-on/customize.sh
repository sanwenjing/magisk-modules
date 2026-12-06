#!/system/bin/sh
SKIPUNZIP=0

ui_print "- 开机自动开蓝牙"

if [ -f /data/adb/bt-auto-on.conf ]; then
  ui_print "- 保留已有配置 /data/adb/bt-auto-on.conf"
else
  cp -f "$MODPATH/bt-auto-on.conf.sample" /data/adb/bt-auto-on.conf
  ui_print "- 已生成配置 /data/adb/bt-auto-on.conf"
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/customize.sh" 0 0 0755

ui_print "- 重启生效；开机后若蓝牙没起来，会在 30~330 秒内自动打开"
