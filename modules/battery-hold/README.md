# 电量保持 battery-hold

给**拆掉电池、用假电池或直供电**的机器用。这类改装之后，系统的电量计拿不到真实的库仑信号，但仍按原来的放电曲线往下算，最后读数掉到 0 触发关机保护——明明一直有电，机器却自己关了。

这个模块把上报给系统的电量和充电状态钉住，让读数停在设定值，系统就不会因为“没电”关机。

## 安装

Magisk → 模块 → 从本地安装 → 选 `battery-hold-v1.0.zip` → 重启。

首次安装生成 `/data/adb/battery-hold.conf`。

## 配置

```sh
su -c 'vi /data/adb/battery-hold.conf'
```

| 键 | 默认 | 说明 |
| --- | --- | --- |
| `LEVEL` | 100 | 上报的电量，建议 90~100 |
| `STATUS` | 2 | 2=充电中，3=放电中，4=未充电，5=已充满 |
| `SET_AC` | 0 | 1=让系统认为接着 AC，某些 ROM 借此解除性能限制 |
| `SET_PRESENT` | 1 | 1=让系统认为电池在位 |
| `SET_TEMP` | 0 | 上报温度，单位 0.1℃（300=30℃），0=不改 |
| `INTERVAL` | 30 | 重设间隔 |

改完重启生效。

## 原理

分两条路走：

1. 优先用 `cmd battery set level/status/present/...`（Android 11+ 的官方 shell 命令）
2. 不支持就退回 `dumpsys battery set level/status/...`

系统的电池 HAL 会周期性把值覆盖回去，所以模块每 `INTERVAL` 秒重设一次，并且开机阶段会每 5 秒重试一次，直到成功——这是为了抢在系统判定“0% 关机”之前把值拉回来。

## 更新日志

**v1.3**（2026-12-06）新增看门狗：守护进程被系统杀掉（低内存回收、手动 kill）后 20 秒内自动拉起。守护进程本身每轮循环都会复查状态，缺的只是“它还活着”这一环，现在由 `bin/battery-hold-watchdog.sh` 补上；卸载脚本会先停看门狗再停守护进程，`post-fs-data.sh` 顺带清 `battery-hold.wd.pid`。

**v1.2**（2026-12-06）新增 `uninstall.sh`：卸载模块时结束守护进程、清掉 pid 锁，并把系统真实电量读数（`cmd battery reset`）恢复。之前卸载后进程会跑到下次重启才消失。

**v1.1**（2026-12-06）修复守护进程开机后退出、电量继续下降。

现象：装完当天还好，重启几次之后 `dumpsys battery` 里的 level 又开始按真实值掉，日志停在某一次启动。

两个原因：
- `service.sh` 用 `exec ... &` 起子进程，没有脱离会话，脚本退出时子进程被一起挂断
- pid 锁只判断 `/proc/<pid>` 是否存在，重启后 PID 被别的进程复用，下次启动会误判“已在运行”

修法：
- 改用 `setsid`（没有则 `nohup`）启动守护
- 新增 `post-fs-data.sh`，每次开机清掉 pid 文件
- 锁改成读 `/proc/<pid>/cmdline`，确认是 `battery-hold` 才认为存活


## 验证

```sh
su -c 'tail -f /data/adb/battery-hold.log'
su -c 'dumpsys battery | head -8'
```

日志：

```
[2026-12-06 10:00:05] applied via cmd, level=100 status=2, dumpsys reports level=100
```

`dumpsys battery` 里 `level: 100`、`status: 2` 就对了。

## 注意

- **这只改系统“看到”的数，不改变实际供电。** 如果掉电是因为供电功率不够（负载高时电压跌落），这个模块救不了，得从电源端解决。
- 改完之后电量百分比不再变化，电池统计、耗电排行之类的数据会失真。
- 想恢复真实读数：`su -c 'dumpsys battery reset'`，或停用模块重启。
- 部分深度定制 ROM 的 BatteryService 会忽略这些 set 命令，日志里会写 `cannot set battery level via cmd or dumpsys`。

## Magisk 管理

- 在 Magisk App 里禁用/启用、卸载都正常。禁用后重启即不再运行。
- 不想重启就停：把 `/data/adb/battery-hold.conf` 的 `ENABLE` 改成 `0`，守护进程会在一个周期（约 30 秒）内执行 `dumpsys battery reset` 把上报恢复成真实值，然后退出；看门狗同步退出。
- 在 Magisk 里点禁用（模块目录出现 `disable` 文件）时同样会收尾退出，不必等重启。
- 直接卸载会执行 `uninstall.sh`：杀进程并 `battery reset`。
