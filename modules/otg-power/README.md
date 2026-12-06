# OTG 供电 otg-power

开机后自动打开 OTG 供电（VBUS 5V），并持续保持，供 USB 网卡、U 盘、移动硬盘、键鼠、串口模块等外设取电。很多机器默认 OTG 只在插上配件时才短暂供电，或者被省电策略关掉，这个模块就是把它钉住。

## 安装

Magisk → 模块 → 从本地安装 → 选 `otg-power-v1.0.zip` → 重启。

首次安装生成 `/data/adb/otg-power.conf`。

## 配置

```sh
su -c 'vi /data/adb/otg-power.conf'
```

| 键 | 默认 | 说明 |
| --- | --- | --- |
| `ENABLE` | 1 | 0 停用 |
| `MODE` | keep | keep=持续保持；once=开机写一次就不管 |
| `INTERVAL` | 30 | keep 模式下多久重写一次 |
| `STARTUP_DELAY` | 20 | 开机后等多少秒再动手，给 USB 控制器初始化 |
| `OTG_PATH` | auto | 控制节点，自动探测不到时手填 |

**注意**：键名是 `OTG_PATH`，不要写成 `PATH`。`PATH` 是 shell 的搜索路径变量，覆盖它会直接让脚本里的命令全部找不到。

## 验证

```sh
su -c 'tail -f /data/adb/otg-power.log'
su -c 'cat /sys/class/power_supply/usb/otg_switch'
```

日志里 `started, mode=keep node=...` 就说明找对节点了。插上 U 盘 / 网卡看是否能识别：

```sh
su -c 'lsusb'          # 需要 busybox 或 usbutils
su -c 'ifconfig -a'    # 插 USB 网卡会出现新的 eth1 / usb0
```

## 找不到节点

```sh
su -c 'ls /sys/class/power_supply/usb/'
su -c 'ls /sys/class/qcom-smb/otg/ 2>/dev/null'
su -c 'find /sys -name "*otg*" -maxdepth 6 2>/dev/null'
```

常见：

- `/sys/class/power_supply/usb/otg_switch`（写 1 开）
- `/sys/class/power_supply/usb/otg_enable`（写 1 开）
- `/sys/class/qcom-smb/otg/disable`（写 0 开，反向）

把能写的那个填进 `OTG_PATH`。

## 注意

- **OTG 供电和充电共用 USB 口**，开着 OTG 时基本没法同时快充，这是硬件决定的。
- 有些机器需要配合 `CONFIG_USB_CONFIGFS` 或内核开关，内核完全不支持时无解。
- 长期大电流外接（移动硬盘）会让机身发热，属于正常现象。
