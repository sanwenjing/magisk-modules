# 开机自动开蓝牙 (bt-auto-on)

有些机型开机后蓝牙不会自己起来。这个模块在每次开机后检查一次：系统记录为"应该开"
但实际没开，就自己把它打开。

## 行为

1. 开机 late_start 启动，等 `WAIT`（默认 30）秒 + `sys.boot_completed=1` + 蓝牙服务可读。
2. `state: ON` → 记一行日志，退出，不做任何事。
3. `bluetooth_on != 1`（上次你亲手关的）→ 按你的意图保持关闭，退出。
4. 否则：需要时清空 MIUI 的开关记录（见下），然后 `svc bluetooth enable`，
   每 10 秒复查，最多 `TIMEOUT`（默认 300）秒。
5. 试几次仍不奏效且屏幕熄着，会短暂唤醒屏幕再试；成功后被模块唤醒的屏幕会重新熄掉。

窗口结束后彻底退出，白天你手动关蓝牙不会再被打开。

## 为什么这么绕（实测记录，Redmi Note 9 Pro / MIUI 14 / Android 12）

| 现象 | 原因 |
|---|---|
| `cmd bluetooth_manager enable` 返回 `No shell command implementation.` | 该 ROM 没有这个 shell 实现，只有 `svc bluetooth enable` 可用 |
| 开机早期 enable 返回成功但状态纹丝不动 | BluetoothManagerService 还在初始化，请求被静默丢弃，要等 `sys.boot_completed=1` |
| 关掉蓝牙后 10 分钟内怎么都开不起来 | MIUI 的节流：开关历史记在 `Settings.Global.ENABLE_BLUETOOTH_RECORD`，最近出现过"关闭蓝牙"就拒绝 enable。系统每次关机自己会写一条，所以开机常被挡住 |
| 屏幕熄着时蓝牙栈迟迟不启动 | `com.android.bluetooth` 进程没被拉起，enable 请求压着；短暂唤醒屏幕即可 |

清记录前后的对照：带"关闭蓝牙"记录时 enable 被拒；清掉后同一秒的 enable 就成功。
实测清记录 + enable 10 秒内起效。

## 配置 `/data/adb/bt-auto-on.conf`

| 键 | 默认 | 说明 |
|---|---|---|
| `ENABLE` | 1 | 0 = 停用模块逻辑 |
| `WAIT` | 30 | 开机后先等多少秒 |
| `TIMEOUT` | 300 | 重试总时长（秒） |
| `CLEAR_RECORD` | 1 | 需要时清空 MIUI 开关记录，解除节流 |
| `WAKE_SCREEN` | 1 | 必要时短暂唤醒屏幕再试 |

立即重跑一次：`su -c "sh /data/adb/modules/bt_auto_on/service.sh"`

## 日志

`/data/adb/bt-auto-on.log`，超过 64KB 自动清空。典型两行：

```
[2026-12-06 11:13:57] 开机检查：state=OFF，bluetooth_on=1
[2026-12-06 11:13:57] 已清空 MIUI 开关记录（解除节流）
[2026-12-06 11:14:08] 已开启蓝牙（第 1 次尝试，用时 10s）
```

## 卸载

没有常驻进程，卸载后蓝牙保持当前状态，配置与日志默认保留。
