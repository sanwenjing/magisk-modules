#!/system/bin/sh
# Magisk installer script
SKIPUNZIP=0

ui_print "- 充电阈值模块"

if [ -f /data/adb/charge-limit.conf ]; then
  ui_print "- 保留已有配置 /data/adb/charge-limit.conf"
else
  cp -f "$MODPATH/charge-limit.conf.sample" /data/adb/charge-limit.conf
  ui_print "- 已生成配置 /data/adb/charge-limit.conf"
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/customize.sh" 0 0 0755
set_perm_recursive "$MODPATH/bin" 0 0 0755 0755

rm -f /data/adb/charge-limit.pid

ui_print "- 默认充到 80% 停、降到 75% 恢复，改配置后重启生效"
