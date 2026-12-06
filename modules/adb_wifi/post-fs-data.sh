#!/system/bin/sh
# 开机把 adb 切到 TCP 5555（persist.adb.tcp.port 会保留，重启后仍然生效）
setprop persist.adb.tcp.port 5555
setprop service.adb.tcp.port 5555
stop adbd
start adbd
