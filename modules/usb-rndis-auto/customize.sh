#!/system/bin/sh
SKIPUNZIP=0

ui_print "- USB RNDIS Auto"

if [ -f /data/adb/usb-rndis.conf ]; then
  ui_print "- 保留已有配置 /data/adb/usb-rndis.conf"
else
  cp -f "$MODPATH/usb-rndis.conf.sample" /data/adb/usb-rndis.conf
  ui_print "- 已生成配置 /data/adb/usb-rndis.conf"
fi

# 清掉上一次运行留下的 pid，避免重启后 PID 复用导致守护进程不启动
rm -f /data/adb/usb-rndis/watch.pid

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/customize.sh" 0 0 0755
set_perm_recursive "$MODPATH/bin" 0 0 0755 0755

ui_print "- 插线后自动开 RNDIS，拔线恢复 mtp,adb"
