#!/system/bin/sh
# 卸载：杀掉守护进程和看门狗，还原 settings，删掉开机守卫
#
# captive_portal_mode 是持久设置，模块删了不会自动恢复，必须在这里还原。

for f in /data/adb/captive-portal-off.wd.pid /data/adb/captive-portal-off.pid; do
    [ -f "$f" ] || continue
    p=$(cat "$f" 2>/dev/null)
    [ -n "$p" ] && kill "$p" 2>/dev/null
    rm -f "$f"
done

# 用 delete 而不是 put 1：原值是 null，回到系统默认而不是覆盖它
settings delete global captive_portal_mode 2>/dev/null

rm -f /data/adb/service.d/zz-captive-portal-restore.sh

echo "[$(date '+%Y-%m-%d %H:%M:%S')] 模块被卸载，已还原 captive_portal_mode 并删除开机守卫" >> /data/adb/captive-portal-off.log
exit 0
