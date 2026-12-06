# OTG 供电 otg-power

开机后自动打开 OTG 供电（VBUS 5V）并保持，供 USB 网卡、U 盘、移动硬盘、键鼠、串口模块等外设取电。很多机器默认 OTG 只在插上配件时才短暂供电，或者被省电策略关掉，这个模块就是把它钉住。

## 和 USB 网络共享（RNDIS）的关系

同一个 USB 口在同一时刻只能是 host 或 device：

- 开 OTG 供电 → 手机是 **host**
- RNDIS / MTP / ADB 连电脑 → 手机是 **device**

两者互斥。所以 v1.1 默认 `MODE=auto`，会检测 `/sys/class/udc/*/state`：状态是 `configured` 就说明手机正在当 device 用（接了电脑），此时模块主动把 OTG 关掉让位；拔掉电脑后自动恢复。这样不会和 `usb-rndis-auto` 抢口，也不会导致 RNDIS 反复掉线。

## 安装

Magisk → 模块 → 从本地安装 → 选 `otg-power-v1.1.zip` → 重启。

首次安装生成 `/data/adb/otg-power.conf`。

## 配置

```sh
su -c 'vi /data/adb/otg-power.conf'
```

| 键 | 默认 | 说明 |
| --- | --- | --- |
| `ENABLE` | 1 | 0 停用 |
| `MODE` | auto | auto=带 device 模式检测；keep=无条件保持；once=开机写一次 |
| `INTERVAL` | 30 | 检查/重写间隔 |
| `STARTUP_DELAY` | 20 | 开机后等多少秒再动手 |
| `OTG_PATH` | auto | 控制节点，探测不到时手填 |

**注意**：键名是 `OTG_PATH`，不是 `PATH`。`PATH` 是 shell 的搜索路径变量，覆盖它会让脚本里所有命令失效。

## 验证

```sh
su -c 'tail -f /data/adb/otg-power.log'
su -c 'cat /sys/class/power_supply/usb/otg_switch'
```

auto 模式的日志会看到让位和恢复：

```
[2026-12-06 10:00:20] started, mode=auto node=/sys/class/power_supply/usb/otg_switch
[2026-12-06 10:30:11] usb host connected (device mode), OTG released
[2026-12-06 10:35:40] usb host gone, OTG re-enabled
```

## 找不到节点

```sh
su -c 'ls /sys/class/power_supply/usb/'
su -c 'ls /sys/class/qcom-smb/otg/ 2>/dev/null'
```

常见：

- `/sys/class/power_supply/usb/otg_switch`（写 1 开）
- `/sys/class/power_supply/usb/otg_enable`（写 1 开）
- `/sys/class/qcom-smb/otg/disable`（写 0 开，反向）

## 注意

- OTG 供电和充电共用 USB 口，开着 OTG 时基本没法同时快充，这是硬件决定的。
- 想给外设供电的同时让电脑上网，只能靠带外接供电的 USB 集线器。
- 长期大电流外接（移动硬盘）会让机身发热，属于正常现象。

## 更新日志

**v1.4**（2026-12-06）新增看门狗：守护进程被系统杀掉（低内存回收、手动 kill）后 20 秒内自动拉起。守护进程本身每轮循环都会复查状态，缺的只是“它还活着”这一环，现在由 `bin/otg-power-watchdog.sh` 补上；卸载脚本会先停看门狗再停守护进程，`post-fs-data.sh` 顺带清 `otg-power.wd.pid`。

**v1.3**（2026-12-06）新增 `uninstall.sh`：卸载模块时结束守护进程、清掉 pid 锁，并把OTG 供电关闭恢复。之前卸载后进程会跑到下次重启才消失。

**vv1.2**（2026-12-06）修复开机后守护进程退出、功能静默失效。

和 battery-hold 同一个坑：
- `service.sh` 原来是 `exec ... &`，子进程没脱离会话，脚本退出时被一起挂断
- pid 锁只判断 `/proc/<pid>` 存在，重启后 PID 被复用会误判“已在运行”

现在改为 `setsid`（无则 `nohup`），新增 `post-fs-data.sh` 每次开机清 pid，锁改成校验 `/proc/<pid>/cmdline` 里确实是本模块脚本。
## Magisk 管理

- 在 Magisk App 里禁用/启用、卸载都正常。禁用后重启即不再运行。
- 不想重启就停：把 `/data/adb/otg-power.conf` 的 `ENABLE` 改成 `0`，守护进程会在一个周期内关掉 OTG 供电再退出，看门狗同步退出。
- 在 Magisk 里点禁用（模块目录出现 `disable` 文件）时同样会关 OTG 后退出。
- 直接卸载会执行 `uninstall.sh`：杀进程并把 OTG 节点写回关闭。
