#!/system/bin/sh
# 安装时执行：配好配置文件、打印使用说明
# 已有配置要保留（升级时不覆盖用户改过的值）

ui_print "- 模块中文名"

CONF=/data/adb/my-module.conf
if [ -f "$SAMPLE/my-module.conf.sample" ]; then
    if [ -f "$CONF" ]; then
        ui_print "- 保留已有配置 $CONF"
    else
        cp -f "$SAMPLE/my-module.conf.sample" "$CONF"
        ui_print "- 已生成默认配置 $CONF"
    fi
    set_perm "$CONF" 0 0 0644
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm_recursive "$MODPATH/bin" 0 0 0755 0755

# 用户必须自己做的事写在这里，装的时候就能看到
ui_print "- 以下设置不做的话，模块不会按预期工作："
ui_print "  1) ..."
ui_print "- 改配置：编辑 $CONF，立即生效"
