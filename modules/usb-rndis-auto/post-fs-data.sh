#!/system/bin/sh
# 早期阶段：把脚本拷到 /data/adb 下运行，避免模块目录只读/被卸载后僵死
MODDIR=${0%/*}

mkdir -p /data/adb/usb-rndis
cp -f "$MODDIR/bin/usb-rndis-watch.sh" /data/adb/usb-rndis/watch.sh 2>/dev/null
cp -f "$MODDIR/bin/rndis-ctl.sh" /data/adb/usb-rndis/ctl.sh 2>/dev/null
chmod 0755 /data/adb/usb-rndis/*.sh 2>/dev/null

# 刚开机不可能已有守护进程在跑，清掉上一次的 pid，
# 否则重启后 PID 被复用会让 watchdog 误判“已在运行”而直接退出（v1.2 修复）
rm -f /data/adb/usb-rndis/watch.pid

# 配置文件不存在则补一份
[ -f /data/adb/usb-rndis.conf ] || cp -f "$MODDIR/usb-rndis.conf.sample" /data/adb/usb-rndis.conf 2>/dev/null
chmod 0644 /data/adb/usb-rndis.conf 2>/dev/null
