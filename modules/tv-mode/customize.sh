#!/system/bin/sh
SKIPUNZIP=0

ui_print "- 电视模式（定时启动 App）"

if [ -f /data/adb/tv-mode.conf ]; then
  ui_print "- 保留已有配置 /data/adb/tv-mode.conf"
else
  cp -f "$MODPATH/tv-mode.conf.sample" /data/adb/tv-mode.conf
  ui_print "- 已生成配置 /data/adb/tv-mode.conf"
  ui_print "  默认窗口 18:00-21:30，App: com.vasthread.webviewtv.v2"
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
for f in service.sh post-fs-data.sh uninstall.sh customize.sh bin/tv-mode.sh; do
  [ -f "$MODPATH/$f" ] && set_perm "$MODPATH/$f" 0 0 0755
done

ui_print "- 以下两件事不做，长期当电视用会不正常："
ui_print "  1) 关闭锁屏密码（域：设置 → 指纹、人脸与密码 → 关闭密码）"
ui_print "     有密码的话脚本只能解无密码锁屏，会停在锁屏界面"
ui_print "  2) 开启插电常亮（开发者选项 → 不锁定屏幕 / 充电时屏幕不休眠）"
ui_print "     否则系统按超时熄屏，App 会被打断"
ui_print "- 改窗口/换 App：编辑 /data/adb/tv-mode.conf，立即生效"
ui_print "- 看状态：su -c \"sh /data/adb/modules/tv_mode/bin/tv-mode.sh status\""
