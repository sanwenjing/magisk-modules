# magisk-modules

个人自用的 Magisk 模块合集，两个模块都直接以 Magisk 可刷入的 zip 形式放在仓库根目录，下载后照常「从本地安装」即可。

| 文件 | 模块 | 版本 | 作用 |
| --- | --- | --- | --- |
| `adb_wifi.zip` | 开机自启动无线调试 | 1.0.0 | 开机自动把 adb 切到 TCP 5555 |
| `usb-rndis-auto-v1.1.zip` | USB RNDIS Auto | v1.1 | 插 USB 线自动开 RNDIS 网络共享，拔线恢复 |

## 1. 开机自启动无线调试（adb_wifi.zip）

模块 id `adbwifi`，作者 42565592+sanwenjing@users.noreply.github.com。

原理很简单：开机 `post-fs-data` 阶段执行

```sh
setprop persist.adb.tcp.port 5555
setprop service.adb.tcp.port 5555
stop adbd
start adbd
```

于是每次开机 adbd 都监听 5555 端口，同一局域网内直接 `adb connect 手机IP:5555` 就能连，不用再插线敲 `adb tcpip 5555`。

- 前提：手机和电脑在同一网段，且手机在「开发者选项」里已打开 USB 调试。
- 注意：无线调试默认不鉴权以外的任何保护，别在公共网络上长期开着；不用时可以 Magisk 里停用模块重启。

安装：Magisk → 模块 → 从本地安装 → 选 `adb_wifi.zip` → 重启。

## 2. USB RNDIS Auto（usb-rndis-auto-v1.1.zip）

模块 id `usb_rndis_auto`，版本 v1.1（versionCode 2）。

插上 USB 数据线时自动开启 RNDIS 网络共享（手机当 USB 网卡给电脑上网），拔线后自动恢复原来的 MTP + ADB 模式。

**能否使用取决于内核是否还保留 rndis/ncm 功能**，Android 12+ 的部分定制内核会把它删掉。装之前可以确认：

```sh
su -c 'ls /config/usb_gadget/g1/functions'
```

看到 `rndis.gs0`（或只有 `ncm.gs0` / `ecm.gs0`）即可用。

工作方式：`service.sh` 开机拉起守护进程，每 2 秒读一次 `/sys/class/udc/*/state`，只有状态变成 `configured`（对面是主机而不是充电器）才动作，按 `cmd tethering start --usb` → `svc usb setFunctions rndis` → `setprop sys.usb.config rndis,adb` 三级回退尝试；拔线连续 12 秒读不到连接才判定为真拔出，然后关闭共享并恢复 `mtp,adb`。

配置文件首次安装生成在 `/data/adb/usb-rndis.conf`，升级不覆盖。常用排查：

```sh
su -c 'tail -f /data/adb/usb-rndis.log'
su -c 'sh /data/adb/usb-rndis/ctl.sh status'   # 或 on / off
```

电脑侧会出现 RNDIS 网卡，手机 `rndis0` 为 `192.168.42.129`，电脑自动拿 `192.168.42.x`，网关即手机。

完整说明（含常见问题、卸载、目录结构）见 zip 内 `README.md`。

## 许可

自用模块，按现状提供，刷机有风险，自行承担。
