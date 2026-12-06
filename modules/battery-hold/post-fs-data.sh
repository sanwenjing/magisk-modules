#!/system/bin/sh
# 早期阶段：清掉上一次的 pid 锁
# 刚开机不可能已有守护进程在跑，留着旧 pid 会因 PID 复用导致误判
rm -f /data/adb/battery-hold.pid
rm -f /data/adb/battery-hold.wd.pid
