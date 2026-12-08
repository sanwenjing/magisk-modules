#!/system/bin/sh
# 安装时执行：生成配置、安装开机还原守卫、打印说明
# 已有配置要保留（升级时不覆盖用户改过的值）

ui_print "- 关闭联网探测（captive portal）"

CONF=/data/adb/captive-portal-off.conf
if [ -f "$MODPATH/captive-portal-off.conf.sample" ]; then
    if [ -f "$CONF" ]; then
        ui_print "- 保留已有配置 $CONF"
    else
        cp -f "$MODPATH/captive-portal-off.conf.sample" "$CONF"
        ui_print "- 已生成默认配置 $CONF"
    fi
    set_perm "$CONF" 0 0 0644
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/customize.sh" 0 0 0755
set_perm_recursive "$MODPATH/bin" 0 0 0755 0755

# 开机还原守卫：Magisk 禁用模块后不会再执行本模块的任何脚本，
# 但 settings 里的值是持久的。这个守卫放在 /data/adb/service.d/，
# 与模块启用状态无关，只要 Magisk 在开机就会跑，用来兜底还原。
GUARD=/data/adb/service.d/zz-captive-portal-restore.sh
mkdir -p /data/adb/service.d
cat > "$GUARD" <<'EOS'
#!/system/bin/sh
# 由 captive-portal-off 模块安装：模块未启用或已被删除时，把 captive_portal_mode 还原成系统默认。
# 不依赖模块目录里的脚本，所以模块被 Magisk 禁用后依然会执行。
MOD=/data/adb/modules/captive_portal_off
i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ "$i" -lt 180 ]; do
    sleep 1
    i=$((i + 1))
done
if [ ! -d "$MOD" ] || [ -f "$MOD/disable" ]; then
    settings delete global captive_portal_mode 2>/dev/null
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [guard] 模块未启用，已还原 captive_portal_mode" >> /data/adb/captive-portal-off.log
fi
EOS
chmod 0755 "$GUARD"
ui_print "- 已安装开机还原守卫 $GUARD"

ui_print "- 以下设置不做的话，模块不会按预期工作："
ui_print "  1) 装完重启一次，或等最多 30 秒让守护进程写入设置"
ui_print "- 改配置：编辑 $CONF，立即生效"
ui_print "- 验证：settings get global captive_portal_mode 应返回 0"
