#!/system/bin/sh
# 卸载：把开机自动开的无线调试关掉，恢复到「只走 USB」的默认状态
#
# 这一步必须做：persist.adb.tcp.port 是持久属性，模块删了它也不会自己消失，
# 不清掉的话下次开机 adbd 还会监听 5555。

setprop persist.adb.tcp.port ""
setprop service.adb.tcp.port ""
stop adbd
start adbd
