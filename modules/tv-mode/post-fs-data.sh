#!/system/bin/sh
# 早期阶段：清掉上一次的 pid 锁，避免 PID 复用导致误判"已在运行"
rm -f /data/adb/tv-mode.pid
rm -f /data/adb/tv-mode.wd.pid
