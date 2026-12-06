#!/system/bin/sh
SKIPUNZIP=0

ui_print "- USB 用途弹窗拦截"

if [ -f /data/adb/usb-dialog-off.conf ]; then
  ui_print "- 保留已有配置 /data/adb/usb-dialog-off.conf"
else
  cp -f "$MODPATH/usb-dialog-off.conf.sample" /data/adb/usb-dialog-off.conf
  ui_print "- 已生成配置 /data/adb/usb-dialog-off.conf"
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/customize.sh" 0 0 0755

ui_print "- 重启后生效；需要切换 MTP 时到 设置 → 连接与共享 → USB 手动选"
