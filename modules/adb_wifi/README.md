# 开机自启动无线调试（adbwifi）

开机自动把 adbd 切到 TCP 5555，手机不插线也能 `adb connect <手机IP>:5555`。

原理就三行，在 `post-fs-data` 阶段执行：

```sh
setprop persist.adb.tcp.port 5555
setprop service.adb.tcp.port 5555
stop adbd
start adbd
```

`persist.` 前缀的属性会写进 `/data/property`，重启后仍在，所以之后每次开机 adbd 都直接监听 5555。

## 注意

- 无线调试等于把 adb 暴露在局域网上，谁在同一网段谁都能连。别的不说，公共 WiFi 上别开。
- 想临时关掉：`su -c 'setprop persist.adb.tcp.port ""; stop adbd; start adbd'`，或者直接用 Magisk 的禁用开关（要重启）。

## 卸载

`uninstall.sh` 会把 `persist.adb.tcp.port` 清空并重启 adbd，恢复到只走 USB 的默认状态。
如果只禁用模块而不卸载，这个属性会留着，无线调试下次开机照样起来——这是 v1.0.0 的遗留问题，v1.0.1 补上了卸载脚本，并把它纳入了源码目录。
