# magisk-modules

个人自用的 Magisk 模块合集。根目录的 zip 可以直接刷，`modules/` 下是源码，改完用 `tools/build.ps1` 重新打包。

| 文件 | 模块 | 版本 | 作用 |
| --- | --- | --- | --- |
| `adb_wifi.zip` | 开机自启动无线调试 | 1.0.0 | 开机自动把 adb 切到 TCP 5555 |
| `usb-rndis-auto-v1.4.zip` | USB RNDIS Auto | v1.2 | 插 USB 线自动开 RNDIS 网络共享，拔线恢复（v1.2 修复重启后不自动开启） |
| `charge-limit-v1.3.zip` | 充电阈值 | v1.1 | 充到 80% 停、掉到 75% 恢复，护电池（v1.1 修守护进程退出） |
| `otg-power-v1.4.zip` | OTG 供电 | v1.2 | 开机打开并保持 OTG 供电，检测到 device 模式自动让位（v1.2 修守护进程退出） |
| `auto-hotspot-v1.3.zip` | 自动开热点 | v1.1 | 开机 / 插充电器自动开热点，当移动 WiFi（v1.1 修守护进程退出） |
| `battery-hold-v1.3.zip` | 电量保持 | v1.1 | 假电池 / 直供电机器，把上报电量钉住，防止掉到 0 关机（v1.1 修守护进程退出） |
| `usb-dialog-off-v1.0.zip` | USB 用途弹窗拦截 | v1.0 | 插 USB 不再弹“USB 用于”选择框，默认仅充电 |
| `bt-auto-on-v1.3.zip` | 开机自动开蓝牙 | v1.3 | 开机后蓝牙没起来就自己打开，清掉 MIUI 的“刚关过不许开”节流 |
| `tv-mode-v1.0.1.zip` | 电视模式（定时启动 App） | v1.0.1 | 每天 18:00–21:30 自动亮屏拉起指定 App，到点停 App + 熄屏，窗口外不管 |

各模块的详细说明、配置项和排错，见 `modules/<模块名>/README.md`。

## 下载

每个模块按自己的版本单独发 Release，tag 名与 zip 文件名一致：

**https://github.com/sanwenjing/magisk-modules/releases**

| 模块 | tag | 直链 |
| --- | --- | --- |
| 开机自启动无线调试 | `adb_wifi-v1.0.0` | [release](https://github.com/sanwenjing/magisk-modules/releases/tag/adb_wifi-v1.0.0) |
| USB RNDIS Auto | `usb-rndis-auto-v1.4` | [release](https://github.com/sanwenjing/magisk-modules/releases/tag/usb-rndis-auto-v1.4) |
| 充电阈值 | `charge-limit-v1.3` | [release](https://github.com/sanwenjing/magisk-modules/releases/tag/charge-limit-v1.3) |
| OTG 供电 | `otg-power-v1.4` | [release](https://github.com/sanwenjing/magisk-modules/releases/tag/otg-power-v1.4) |
| 自动开热点 | `auto-hotspot-v1.3` | [release](https://github.com/sanwenjing/magisk-modules/releases/tag/auto-hotspot-v1.3) |
| 电量保持 | `battery-hold-v1.3` | [release](https://github.com/sanwenjing/magisk-modules/releases/tag/battery-hold-v1.3) |
| USB 用途弹窗拦截 | `usb-dialog-off-v1.0` | [release](https://github.com/sanwenjing/magisk-modules/releases/tag/usb-dialog-off-v1.0) |
| 开机自动开蓝牙 | `bt-auto-on-v1.3` | [release](https://github.com/sanwenjing/magisk-modules/releases/tag/bt-auto-on-v1.3) |
| 电视模式 | `tv-mode-v1.0.1` | [release](https://github.com/sanwenjing/magisk-modules/releases/tag/tv-mode-v1.0.1) |

仓库根目录的 zip 和 release 里挂的是同一份文件，两边都能下。

## 模块一：开机自启动无线调试（adb_wifi.zip）

模块 id `adbwifi`，作者 sanwenjing。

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

## 模块二：USB RNDIS Auto（usb-rndis-auto-v1.4.zip）

模块 id `usb_rndis_auto`，版本 v1.2（versionCode 3）。v1.2 修了一个重启后 RNDIS 不再自动开启的 bug：旧版只看 `/proc/<pid>` 是否存在来判断守护进程是否在跑，重启后 PID 被复用就会误判，直接退出。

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

## 目录结构

```
magisk-modules/
├── adb_wifi.zip                  # 早期模块，只有 zip
├── usb-rndis-auto-v1.4.zip
├── charge-limit-v1.3.zip         # 源码在 modules/charge-limit/，打包产物
├── otg-power-v1.4.zip
├── auto-hotspot-v1.3.zip
├── battery-hold-v1.3.zip
├── usb-dialog-off-v1.0.zip
├── bt-auto-on-v1.3.zip
├── tv-mode-v1.0.1.zip
├── modules/
│   ├── _common/
│   │   └── watchdog.sh.tpl       # 看门狗模板，五个守护型模块共用这一份源码
│   ├── charge-limit/             # module.prop + customize.sh + service.sh + bin/
│   ├── otg-power/
│   ├── auto-hotspot/
│   ├── battery-hold/
│   ├── usb-dialog-off/
│   ├── bt-auto-on/
│   ├── tv-mode/
│   └── usb-rndis-auto/
└── tools/build.ps1               # 渲染看门狗 + 把 modules/* 打包成根目录 zip
```

`bin/<模块名>-watchdog.sh` 是构建产物，不纳入版本控制（`.gitignore` 里忽略），由 `build.ps1` 从 `modules/_common/watchdog.sh.tpl` 渲染生成。改看门狗逻辑只改模板一处，下次打包四个模块自动同步；手里没有生成物的模块，打包时会被补上。

## 自己改和打包

```powershell
# 改完 modules/<name>/ 下的脚本后
pwsh -File tools/build.ps1
```

脚本会读每个模块的 `module.prop` 拿 `version`，生成 `<目录名>-<version>.zip`，压缩包内根目录就是模块根（`module.prop`、`service.sh` 直接在顶层），Magisk 能直接刷。

打包前会先渲染看门狗：`service.sh` 里引用了 `-watchdog.sh` 的模块，都会从 `modules/_common/watchdog.sh.tpl` 生成 `bin/<模块名>-watchdog.sh`。这份生成物已加入 `.gitignore`，属于构建产物，**不要手改**（改了下次打包会被覆盖）。

另外，如果新打出来的 zip 与已有文件内容完全一致（逐条目比 SHA-256），脚本会打印 `unchanged` 并保留原文件，不会造成无意义的改动和重复上传。

写脚本的几个约定：

- 文件必须是 **UTF-8 无 BOM**，带 BOM 的 `#!/system/bin/sh` 会导致脚本无法执行。
- 脚本里不要用 `local`、数组，Android 的 mksh 不支持。
- 所有日志写 `/data/adb/<模块名>.log`，方便 `tail -f`。
- 守护进程要写 pid 文件做单实例保护。

## 发布一个新版本

以 `charge-limit` 从 v1.0 升到 v1.1 为例：

1. 改 `modules/charge-limit/module.prop` 里的 `version=v1.1`、`versionCode=2`
2. `pwsh -File tools/build.ps1` 生成 `charge-limit-v1.3.zip`
3. `git add -A && git commit -m "charge-limit v1.1: ..."`（钩子会把新 zip 同步到 NAS）
4. `git push`，然后按 zip 名打 tag 并推送：

```powershell
git tag charge-limit-v1.3
git push origin charge-limit-v1.3
```

5. 在 GitHub 上基于该 tag 新建 Release，把 `charge-limit-v1.3.zip` 拖进去

tag 名统一用「目录名-版本号」，和 zip 文件名保持一致；旧版本的 tag 和 Release 保留不动，方便回退。

## 提交时自动同步到 NAS

`.git/hooks/post-commit` 会在每次 `git commit` 之后，把仓库根目录的模块 zip 同步一份到：

```
\\bak.local.com\home\soft\软件大全\手机和电视\手机软件\工具软件\magisk专区\模块
```

行为：

- 只复制内容有变化的 zip（用 `cmp` 比较），同名的旧文件会被覆盖，所以文件名必须带版本号。
- 同一个模块只留最新版：`<模块名>-vX.Y.zip` 前缀相同的旧版本会从共享目录删掉；`adb_wifi.zip` 这种固定名不参与清理。历史版本仍在 Release 里。
- 共享目录不可达时安静跳过，不影响提交。
- 源码比 zip 新会打印提示，提醒你先跑 `tools/build.ps1`（不会自动打包，避免提交后工作区变脏）。
- 日志在 `.git/mirror.log`。

钩子本身不受版本控制，换台机器克隆后执行一次：

```powershell
pwsh -File tools/install-hooks.ps1
```

## 许可

自用模块，按现状提供，刷机有风险，自行承担。
