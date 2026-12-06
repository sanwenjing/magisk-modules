# USB 用途弹窗拦截 usb-dialog-off

每次插上 USB 线，系统都会弹一个「USB 用于」的框让你选：仅限充电 / 传输文件 / 传输照片。这个模块把它拦掉，插上就是静默充电，需要传文件时再去设置里手动切。

在 Redmi Note 8 Pro（MIUI 12.5 / Android 11）上实测通过：禁用后 `am start` 该 Activity 直接被系统拒绝（`Activity class does not exist`），插线不再弹窗。

## 它的做法

弹窗不是普通的通知，而是一个 Activity：

- MIUI：`com.android.settings/.connecteddevice.usb.UsbModeChooserActivity`
  由 `UsbModeChooserReceiver` 在收到 `android.hardware.usb.action.USB_STATE` 广播时拉起
- AOSP：`com.android.settings/.UsbConfirmActivity`

模块在开机 late_start 阶段用 `pm disable` 把这几个组件禁用，系统就没法把它拉起来了。另外把 MIUI 的 `miui.usb.dialog` 属性置 0 做双保险。

## 安装

Magisk → 模块 → 从本地安装 → 选 `usb-dialog-off-v1.0.zip` → 重启。

## 配置

`/data/adb/usb-dialog-off.conf`

| 键 | 默认 | 说明 |
| --- | --- | --- |
| `ENABLE` | 1 | 0=停用（重启后弹窗恢复） |
| `COMPS` | 三个组件 | 要禁用的组件列表，空格分隔 |
| `SET_PROP` | 1 | 是否同时置 `miui.usb.dialog=0` |

改完重启生效。日志在 `/data/adb/usb-dialog-off.log`，会逐条记录 `disabled <组件>` 或 `skip <组件> (原因)`。

## 需要传文件怎么办

弹窗没了不代表功能没了，两条路都能切：

1. 下拉通知栏里的「USB 正在为此设备充电」点一下，选传输文件
2. 设置 → 连接与共享（更多连接方式）→ USB → 选「传输文件」

## 卸载

在 Magisk 里移除模块即可，`uninstall.sh` 会自动把这些组件 `pm enable` 回来，并把 `miui.usb.dialog` 还原为 1，不需要手动修。

## 注意

- 这是**禁用系统组件**，不是改设置，属于比较硬的改法。好处是重启、换线都不会再弹；坏处是如果某天你想让它弹，只能改配置或卸载模块。
- 不同 ROM 组件路径不一样。如果日志里全是 `skip ... (Unknown component)`，说明路径不匹配，用这条命令找：
  ```sh
  su -c 'pm dump com.android.settings | grep -i "usb" | grep -i activity'
  ```
  把找到的组件名填进 `COMPS`。
- 部分 ROM 的「USB 用途」入口就在这个 Activity 里，禁用后设置页的对应项可能点不进去，但不影响通过通知栏切换。
