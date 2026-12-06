# 自动开热点 auto-hotspot

两个触发条件，可单独开关：

- **开机自动开**热点 → 手机常年当路由器用
- **插上充电器自动开**热点 → 出门把它当移动 WiFi，插上车充/充电宝就自动开，不用掏出来点设置

## 安装

Magisk → 模块 → 从本地安装 → 选 `auto-hotspot-v1.0.zip` → 重启。

首次安装生成 `/data/adb/auto-hotspot.conf`，默认 SSID `Phone-AP`、密码 `12345678`，**装完记得改**。

## 配置

```sh
su -c 'vi /data/adb/auto-hotspot.conf'
```

| 键 | 默认 | 说明 |
| --- | --- | --- |
| `ENABLE` | 1 | 0 停用整个模块 |
| `SSID` | Phone-AP | 热点名 |
| `PASSWORD` | 12345678 | 至少 8 位 |
| `SEC` | wpa2 | wpa2 / wpa3 / open |
| `BAND` | auto | auto / 2 / 5 / 6，老系统不支持时会自动退回不带频段参数 |
| `ON_BOOT` | 1 | 开机就开 |
| `ON_CHARGER` | 1 | 插电就开 |
| `OFF_ON_UNPLUG` | 0 | 1=拔电就关 |
| `INTERVAL` | 10 | 检测充电状态的间隔秒数 |

改完重启生效。

### 触发优先级

- `ON_BOOT=1` 视为「常开」，这时 `OFF_ON_UNPLUG` 不生效（拔线也保持）。
- 想「插电才开、拔电就关」，把 `ON_BOOT=0`、`ON_CHARGER=1`、`OFF_ON_UNPLUG=1`。

## 验证

```sh
su -c 'tail -f /data/adb/auto-hotspot.log'
su -c 'cmd wifi status'
```

正常日志：

```
[2026-12-06 09:00:00] started, ssid=Phone-AP on_boot=1 on_charger=1 off_on_unplug=0
[2026-12-06 09:00:02] starting hotspot ssid=Phone-AP sec=wpa2 band=auto
[2026-12-06 09:30:00] charger state changed: 1 (want_ap=1)
```

## 开不起来怎么办

模块按三级顺序尝试：`cmd wifi start-softap` → `cmd tethering start --wifi` → `svc wifi enable` 后重试。三级都失败时每 10 秒重试一次。

手工试一下哪条能用：

```sh
su -c 'cmd wifi start-softap TestAP wpa2 12345678'
su -c 'cmd tethering start --wifi'
```

- `cmd wifi start-softap` 报 `Unknown command`：系统太老（Android 11 以下），把日志发我，改用 `service call` 方式。
- 报权限错误：确认是 Magisk 的 su 而不是普通 root 壳，必要时在 Magisk 里给模块授权。
- Android 13+ 用 `wpa3` 时需要设备支持 SAE，失败就退回 `wpa2`。

## 注意

- 热点开着时 Wi-Fi 客户端功能不可用（同一颗 Wi-Fi 芯片），部分机型可以并发，取决于硬件。
- 开机自动开热点会让手机耗电明显上升，长期插电使用建议同时开充电阈值模块。
- 移动数据必须已开启，否则热点开着也没网。

## 更新日志

**v1.3**（2026-12-06）新增看门狗：守护进程被系统杀掉（低内存回收、手动 kill）后 20 秒内自动拉起。守护进程本身每轮循环都会复查状态，缺的只是“它还活着”这一环，现在由 `bin/auto-hotspot-watchdog.sh` 补上；卸载脚本会先停看门狗再停守护进程，`post-fs-data.sh` 顺带清 `auto-hotspot.wd.pid`。

**v1.2**（2026-12-06）新增 `uninstall.sh`：卸载模块时结束守护进程、清掉 pid 锁，并把模块开的 Wi-Fi 热点关闭恢复。之前卸载后进程会跑到下次重启才消失。

**vv1.1**（2026-12-06）修复开机后守护进程退出、功能静默失效。

和 battery-hold 同一个坑：
- `service.sh` 原来是 `exec ... &`，子进程没脱离会话，脚本退出时被一起挂断
- pid 锁只判断 `/proc/<pid>` 存在，重启后 PID 被复用会误判“已在运行”

现在改为 `setsid`（无则 `nohup`），新增 `post-fs-data.sh` 每次开机清 pid，锁改成校验 `/proc/<pid>/cmdline` 里确实是本模块脚本。
## Magisk 管理

- 在 Magisk App 里禁用/启用、卸载都正常。禁用后重启即不再运行。
- 不想重启就停：把 `/data/adb/auto-hotspot.conf` 的 `ENABLE` 改成 `0`，守护进程会在一个检查周期（约 10 秒）内关掉热点、收尾退出；看门狗也会同时退出，不会又把它拉起来。
- 在 Magisk 里点禁用（模块目录出现 `disable` 文件）时同理：守护进程与看门狗都会自己收尾退出，不用等重启。
- 直接卸载会执行 `uninstall.sh`：杀进程、若热点是模块开的则关掉。
