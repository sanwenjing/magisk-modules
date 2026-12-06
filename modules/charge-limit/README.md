# 充电阈值 charge-limit

电量到 **80%** 自动停止充电，掉到 **75%** 再恢复，减少长期插着充电器满电存放对电池的损耗。适合当床头机、车机、长期插电的备用机。

## 安装

Magisk → 模块 → 从本地安装 → 选 `charge-limit-v1.0.zip` → 重启。

首次安装会生成 `/data/adb/charge-limit.conf`，升级不会覆盖。

## 配置

```sh
su -c 'vi /data/adb/charge-limit.conf'
```

| 键 | 默认 | 说明 |
| --- | --- | --- |
| `ENABLE` | 1 | 0 停用整个模块 |
| `UPPER` | 80 | 充到这个值停 |
| `LOWER` | 75 | 掉到这个值恢复，要比 UPPER 小，形成滞回 |
| `INTERVAL` | 30 | 轮询秒数 |
| `CONTROL` | auto | 控制节点，一般不用改 |

改完重启生效。

## 验证

```sh
su -c 'tail -f /data/adb/charge-limit.log'
```

正常会看到：

```
[2026-12-06 10:00:00] started, upper=80 lower=75 interval=30 ctrl=/sys/class/power_supply/battery/charge_control_limit
[2026-12-06 10:20:00] capacity=80% status=Charging >= 80 -> charging paused
[2026-12-07 07:30:00] capacity=75% status=Discharging -> charging allowed
```

充到 80 后系统电池状态会变成「未充电」，这是正常的。

## 找不到控制节点怎么办

日志里出现 `no writable charge control node found` 说明你的内核没暴露常见节点。先找：

```sh
su -c 'ls /sys/class/power_supply/battery/ | grep -iE "charg|suspend|limit|store"'
```

看到像 `charge_control_limit`、`battery_charging_enabled`、`input_suspend`、`chg_disable` 这类，就把完整路径填到 `CONTROL=`，重启。

写入语义模块会自己按节点名判断（limit 类写百分比，enable 类写 0/1，disable 类反过来写）。如果日志显示节点找到了但电量不降，多半是语义猜错，把节点名告诉我，我加一条映射。

## 注意

- 只控制「是否继续充电」，**不改充电电流和电压**。
- 部分厂商 ROM 有自带的充电保护（比如小米的「充电保护」），会和这个模块打架，二选一。
- 停充后设备靠 USB 供电运行，电量会缓慢下降，掉到 LOWER 才补，属于预期行为。

## 更新日志

**v1.3**（2026-12-06）新增看门狗：守护进程被系统杀掉（低内存回收、手动 kill）后 20 秒内自动拉起。守护进程本身每轮循环都会复查状态，缺的只是“它还活着”这一环，现在由 `bin/charge-limit-watchdog.sh` 补上；卸载脚本会先停看门狗再停守护进程，`post-fs-data.sh` 顺带清 `charge-limit.wd.pid`。

**v1.2**（2026-12-06）新增 `uninstall.sh`：卸载模块时结束守护进程、清掉 pid 锁，并把充电控制成“允许充电”恢复。之前卸载后进程会跑到下次重启才消失。

**vv1.1**（2026-12-06）修复开机后守护进程退出、功能静默失效。

和 battery-hold 同一个坑：
- `service.sh` 原来是 `exec ... &`，子进程没脱离会话，脚本退出时被一起挂断
- pid 锁只判断 `/proc/<pid>` 存在，重启后 PID 被复用会误判“已在运行”

现在改为 `setsid`（无则 `nohup`），新增 `post-fs-data.sh` 每次开机清 pid，锁改成校验 `/proc/<pid>/cmdline` 里确实是本模块脚本。
## Magisk 管理

- 在 Magisk App 里禁用/启用、卸载都正常。禁用后重启即不再运行。
- 不想重启就停：把 `/data/adb/charge-limit.conf` 的 `ENABLE` 改成 `0`，守护进程会在一个周期内**先把充电放开**再退出（不会把机器留在“停充”状态），看门狗同步退出。
- 在 Magisk 里点禁用（模块目录出现 `disable` 文件）时同样先放开充电再退出。
- 直接卸载会执行 `uninstall.sh`：杀进程并把控制节点写回“允许充电”。
