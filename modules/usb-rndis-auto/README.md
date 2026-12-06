# USB RNDIS Auto

Magisk 模块：**插上 USB 数据线时自动开启 RNDIS 网络共享**，拔线后自动恢复原来的 USB 模式（MTP + ADB）。

## 结论先说

可以做，但成败取决于**你手机内核里还有没有 rndis 这个 USB 功能**。

Android 10 之后 Google 一直在推 NCM/ECM，部分 OEM 内核（尤其 Android 12+ 的定制 ROM）把 `rndis` 从 configfs 里删掉了。这种情况下模块会自动回退到 `ncm`（Windows 10/11 免驱也认），若两者都没有则无法实现，需要内核支持。

装之前用一条命令就能确认：

```sh
su -c 'ls /config/usb_gadget/g1/functions; echo ---; cat /sys/class/udc/*/state'
```

看到 `rndis.gs0`（或 `rndis`）即可；只看到 `ncm.gs0` / `ecm.gs0` 也够用。

## 工作原理

1. `service.sh` 在开机 late_start 阶段拉起后台守护进程。
2. 守护进程每 2 秒读一次 `/sys/class/udc/*/state`。只有状态变成 `configured`（说明对面是一台主机，不是充电器）才动作。
3. 触发后按三级方案依次尝试，哪个成功用哪个：
   - `cmd tethering start --usb`（Android 11+ 官方接口，会连 DHCP/NAT 一起起好）
   - `svc usb setFunctions rndis`
   - `setprop sys.usb.config rndis,adb`
4. 拔线后连续 12 秒读不到连接，才判定为真拔出（避开切换功能时的重新枚举抖动），然后执行 `cmd tethering stop --usb` 并恢复 `mtp,adb`。

## 安装

1. 把 `usb-rndis-auto-v1.2.zip` 传到手机。
2. Magisk → 模块 → 从本地安装 → 选 zip。
3. 重启。

首次安装会生成配置文件 `/data/adb/usb-rndis.conf`，升级不会覆盖。

## 更新日志

**v1.4**（2026-12-06）修“插着线但 RNDIS 掉了不恢复”。

原来只在插入那一刻（UDC state 从非 configured 变 configured）触发开启，之后不再检查。如果系统后来把 USB 功能改回 `adb`/`mtp`（切 USB 模式、某些 ROM 解锁后重新配置、模块重装后 init 重建 configfs），监听进程会认为“已经处理过”，于是 RNDIS 一直不回来，直到重新插拔。

现在连着线时每 `REASSERT` 秒（默认 10）检查一次 `sys.usb.config`，发现里面没有 rndis/ncm/ecm 就重开一次。

**v1.3**（2026-12-06）新增 `uninstall.sh`：卸载模块时结束守护进程、清掉 pid 锁，并把USB 功能成默认的 `mtp,adb`恢复。之前卸载后进程会跑到下次重启才消失。

**v1.2**（2026-12-06）修复重启后 RNDIS 不自动开启。

现象：重启后 `sys.usb.config` 停在 `adb`，日志里没有新的 `[watch] 启动`，进程也不在。

原因：`watch.pid` 里存的是重启前的 PID，重启后这个号被别的进程占用了。`service.sh` 和 `watch.sh` 都只判断 `/proc/<pid>` 是否存在，于是误认为"已有实例在运行"直接退出，且退出时不留日志。

修法两层：
- `post-fs-data.sh` 开机时直接删掉 `watch.pid`（刚开机不可能有实例）
- `service.sh` 和 `watch.sh` 改成读 `/proc/<pid>/cmdline`，确认命令行里确实有 `usb-rndis-watch` 才算存活，否则清掉旧锁继续启动

## 验证

插线后看日志：

```sh
su -c 'tail -f /data/adb/usb-rndis.log'
```

正常会看到：

```
[watch] 启动，状态源: /sys/class/udc/a600000.dwc3/state
[watch] 检测到 USB 已连接 (state=configured)，开始开启 RNDIS
[ctl] 准备开启，选用功能: rndis
[ctl] 成功：cmd tethering start --usb
```

手工排查用：

```sh
su -c 'sh /data/adb/usb-rndis/ctl.sh status'   # 看功能支持、UDC 状态、网卡
su -c 'sh /data/adb/usb-rndis/ctl.sh on'       # 手动开
su -c 'sh /data/adb/usb-rndis/ctl.sh off'      # 手动关
```

电脑侧（Windows）设备管理器会出现一个 "RNDIS" 网卡，手机端 `rndis0` 拿到 `192.168.42.129`，电脑自动拿到 `192.168.42.x`，网关 `192.168.42.129`。

## 常见问题

**日志里写"内核未提供 rndis/ncm/ecm 任一 USB 网络功能"**
内核不支持，模块无能为力。可尝试刷第三方内核，或改用无线方案（手机开热点 + 电脑连 Wi-Fi）。

**开了但电脑上不了网**
手机侧 NAT 没起来。手动去设置里点一次"USB 网络共享"再关掉，让系统初始化一次；或检查运营商 APN 是否为 IPv4。

**Windows 显示"未识别的网络"**
RNDIS 在 Win10/11 免驱；老系统（Win7）需手动装 RNDIS 驱动。另外部分国产安全软件会拦截新网卡。

**插充电器也触发了**
不会，充电器不会把 UDC 拉到 `configured`。若真遇到，把配置文件里的 `DETACH_SECONDS` 调大，或改 `AUTO_ON=0` 只观察日志。

**接上后 MTP 文件传输没了**
这是正常的，RNDIS 模式下 UDB 配置里就不含 MTP。要传文件先把线拔了重插并临时停用模块，或把 `RESTORE_ON_UNPLUG` 设为 0 后手动切回来。

**后台进程被杀了**
部分国产 ROM 的"手机管家/省电策略"会清理非常规进程。把 Magisk 加入电池优化白名单，或关闭对应机型的后台清理。

## 卸载

Magisk 里移除模块重启即可。残留文件（不影响使用，可手动删）：

```
/data/adb/usb-rndis.log
/data/adb/usb-rndis.conf
/data/adb/usb-rndis/
/data/adb/usb-rndis.mark
```

## 目录结构

```
usb-rndis-auto/
├── module.prop                 # 模块信息
├── customize.sh                # 安装脚本
├── post-fs-data.sh             # 早期阶段：脚本落地到 /data/adb
├── service.sh                  # 开机拉起守护进程
├── usb-rndis.conf.sample       # 配置模板
└── bin/
    ├── usb-rndis-watch.sh      # 插拔监听主循环
    └── rndis-ctl.sh            # 开关控制器
```

## Magisk 管理

- 在 Magisk App 里禁用/启用、卸载都正常。禁用后重启即不再运行。
- 不想重启就停：把 `/data/adb/usb-rndis.conf` 的 `ENABLE` 改成 `0`，监听进程会在 2 秒内把 USB 功能切回 `mtp,adb` 并退出（实测约 6 秒生效）。
- 在 Magisk 里点禁用（模块目录出现 `disable` 文件）时同样会切回 `mtp,adb` 再退出。
- 注意：真正“只记录不动作”的开关是 `AUTO_ON=0`；`ENABLE=0` 是连监听进程都不留。
- 直接卸载会执行 `uninstall.sh`：杀监听进程并 `svc usb setFunctions mtp,adb`。
- v1.8 修 v1.7 看门狗的实现 bug：我用文件名 `usb-rndis-watch.sh` 去匹配命令行，可进程实际叫 `watch.sh`，导致看门狗每 20 秒误判「守护进程不在」并刷日志（两台真机都复现）。现按实际进程名匹配（`watchdog.env` 里的 `DAEMON_PATTERN`）。
- v1.7 起补了看门狗（`bin/usb-rndis-auto-watchdog.sh`，靠 `watchdog.env` 找到真实进程与 pid）：监听进程被杀后 20 秒内自动拉起，实测 kill 后 pid 从 4258 变 8953，配置在继续生效。
