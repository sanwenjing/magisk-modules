# 电视模式（定时启动 App）

把闲置手机当电视用：每天固定的一个时间段里，自动点亮屏幕并拉起指定的视频 App；
到点自动停掉 App 并熄屏。窗口之外完全不管，不会干扰你正常用手机。

## 行为

| 时机 | 动作 |
|---|---|
| 开机，且当前在窗口内 | 等 `sys.boot_completed=1` → 醒屏 → 解无密码锁屏 → 拉起 App |
| 已经在用，到了窗口开始时间 | 同上（每分钟检查一次，误差 ≤30 秒） |
| 窗口内，屏幕灭了 | 重新点亮（`WAKE_ON_ASLEEP=1` 时） |
| 窗口内，前台不是目标 App | 每 `REASSERT` 秒纠正一次（默认 600 秒；填 0 则不纠正） |
| 窗口结束时间到 | `force-stop` 掉 App + 熄屏，不保留后台 |
| 窗口外 | 什么都不做 |

## 配置 `/data/adb/tv-mode.conf`

改完立即生效（守护进程每轮重新读配置），不用重启。

| 键 | 默认 | 说明 |
|---|---|---|
| `ENABLE` | 1 | 0 = 停用 |
| `START` / `END` | 18:00 / 21:30 | 24 小时制，必须在同一天内（不支持跨零点） |
| `PKG` | com.vasthread.webviewtv.v2 | 目标 App 包名，换 App 只改这一行 |
| `ACTIVITY` | 空 | 想写死 `包名/类名` 时填，留空自动解析启动页 |
| `REASSERT` | 600 | 窗口内纠正跑偏的间隔（秒），0 = 只拉一次 |
| `KEEP_AWAKE` | 1 | 窗口内 `svc power stayon true` 保持常亮 |
| `WAKE_ON_ASLEEP` | 1 | 窗口内屏幕灭了是否重新点亮 |
| `BRIGHTNESS` | 空 | 固定亮度（0-255），留空则不动亮度 |
| `SLEEP_ON_END` | 1 | 到点是否直接熄屏 |

查看状态：`su -c "sh /data/adb/modules/tv_mode/bin/tv-mode.sh status"`

## 两个必须自己做的设置

不做的后果是"到点了但屏幕上还是锁屏/黑屏"，模块管不了：

1. **关掉锁屏密码**（设置 → 指纹、人脸与密码 → 关闭密码）。脚本只能解无密码锁屏
   （`cmd window dismiss-keyguard`），有密码就得人手解锁。
2. **开启插电常亮**（开发者选项 → 不锁定屏幕 / 充电时屏幕不休眠）。否则系统按超时熄屏。

## 通用性

- 不写死机型和 Android 版本，`am start` 被系统拦下时自动退回
  `monkey -p <包名> -c android.intent.category.LAUNCHER 1`。
- 自动解析启动页用 `cmd package resolve-activity`，解析不出来才用 monkey。
- `svc power stayon` 不可用时静默跳过，不影响其它逻辑。

## 日志

`/data/adb/tv-mode.log`，超过 64KB 自动清空。

```
[2026-12-06 18:00:02] 守护进程启动 pid=1234 窗口=18:00-21:30 App=com.vasthread.webviewtv.v2
[2026-12-06 18:00:02] 进入窗口（18:00-21:30），准备拉起 com.vasthread.webviewtv.v2
[2026-12-06 18:00:05] 已在前台：com.vasthread.webviewtv.v2
[2026-12-06 21:30:01] 窗口结束，停掉 App 并熄屏
```

## 卸载

`uninstall.sh` 会停掉守护进程和看门狗，并把屏幕常亮恢复成系统默认。配置与日志保留。

## 更新日志

- v1.0.3：把停用收尾抽成 `shutdown()` / `check_stop()` 函数，和其余五个守护模块写法统一（行为不变）
- v1.0.2：守护进程与看门狗都识别 Magisk 的 `disable` 标记——在 Magisk 里禁用后不用重启，20~30 秒内自己收尾退出；`ENABLE=0` 也从“空转”改成收尾退出
- v1.0.1：修 `status` 子命令被单实例检查直接吞掉（无输出）；修 conf 改动不热生效（现在每轮重读，改完 ≤30 秒起效）
