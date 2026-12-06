#!/system/bin/sh
# 卸载：杀掉守护进程和看门狗，并把模块改过的状态还原
#
# 这是硬性要求：属性和系统组件是持久的，模块删了不会自动恢复。
# 例如 setprop persist.xxx、pm disable 组件、内核节点、svc usb setFunctions。

for f in /data/adb/my-module.wd.pid /data/adb/my-module.pid; do
    [ -f "$f" ] || continue
    p=$(cat "$f" 2>/dev/null)
    [ -n "$p" ] && kill "$p" 2>/dev/null
    rm -f "$f"
done

# TODO: 还原动作
# svc power stayon false
# dumpsys battery reset
# svc usb setFunctions mtp,adb
# setprop persist.xxx ""

echo "[$(date '+%Y-%m-%d %H:%M:%S')] 模块被卸载，已完成收尾" >> /data/adb/my-module.log
exit 0
