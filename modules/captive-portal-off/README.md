# 关闭联网探测（captive portal）

模块 id `captive_portal_off`。

## 为什么要它

Android 连上 WiFi 后会定期访问一个固定的探测地址（AOSP 是 `connectivitycheck.gstatic.com/generate_204`，MIUI 会换成自家域名），**只有返回 204 才认为这个网络能上网**。

连调试设备的热点（ESP32、树莓派、摄像机、路由器后台、随身 WiFi）时，这个请求根本出不去，系统就判定“此网络无法访问互联网”，然后：

- 反复弹“此网络无法访问互联网，是否仍要连接”，每次断线重连都要点一次
- 把这个网络标成未验证，系统倾向于切回移动数据
- 部分应用自己检查网络可用性，直接拒绝在该网络上工作

这个模块把系统级的开关 `captive_portal_mode` 置为 `0`，让 `NetworkMonitor` **不再做这项探测**。于是不弹窗、不判定、不切走，WiFi 一直可用。

## 行为

- `service.sh` 在 late_start 阶段拉起守护进程，守护进程等 `settings` 服务就绪后写入 `captive_portal_mode=0`
- 每 `INTERVAL` 秒复核一次，值被系统或 MIUI 改回去就重新写
- 只在需要时才写（值已经是 0 就跳过），不会反复写 settings 数据库
- 停止时（Magisk 禁用 / `ENABLE=0`）用 `settings delete` 还原成系统默认，不会把值固定成 `1`

## 配置

配置文件：`/data/adb/captive-portal-off.conf`，首次安装生成，升级不覆盖。

| 键 | 默认 | 说明 |
| --- | --- | --- |
| `ENABLE` | `1` | `1` 启用；`0` 立即还原设置并退出 |
| `INTERVAL` | `30` | 复核间隔（秒） |
| `VERBOSE` | `0` | `1` 时每次实际写入都记日志 |

改完立即生效，不用重启。

## 日志

`/data/adb/captive-portal-off.log`

```sh
su -c 'tail -f /data/adb/captive-portal-off.log'
```

正常启动会看到 `已设置 captive_portal_mode=0（原值 null）`，之后不再重复。

## 停用与卸载

三条路径都能把系统状态还原干净：

1. **配置 `ENABLE=0`**：守护进程下一轮（最多 30 秒）发现，还原后退出。
2. **Magisk 里点禁用**：守护进程和看门狗发现模块目录出现 `disable`，同样在 30 秒内还原退出。
3. **点禁用后立刻重启**（守护来不及还原）：`/data/adb/service.d/zz-captive-portal-restore.sh` 会在开机后检查模块状态，未启用就还原。这个守卫与模块启用状态无关，是这类持久设置的兜底。
4. **卸载模块**：`uninstall.sh` 杀进程、`settings delete` 还原、删除开机守卫。

## 验证

```sh
su -c 'settings get global captive_portal_mode'      # 应为 0
su -c 'settings get global captive_portal_mode'      # 禁用后应为 null
```

连一个没有外网的 WiFi，确认不再弹“仍要使用该网络”。

## 已知代价

- **真实的 captive portal 也不会弹登录页了**。去酒店、机场需要网页登录的 WiFi 时，要手动开浏览器，或者临时把 `ENABLE` 改成 0。
- 网络仍然是“未验证”状态。绝大多数应用照常使用，但明确要求 `NET_CAPABILITY_VALIDATED` 的应用仍可能认为没网。
- 只处理 AOSP 的 `captive_portal_mode`。本机（MIUI 14）实测没有 MIUI 私有的探测开关；换到其他 ROM 如果行为不对，先用 `settings list global | grep -i captive` 确认。

## 目录

```
captive-portal-off/
├── module.prop
├── service.sh                     # late_start：拉起守护 + 看门狗
├── customize.sh                   # 生成配置 + 安装开机还原守卫
├── uninstall.sh                   # 还原设置 + 删除守卫
├── captive-portal-off.conf.sample
├── README.md
└── bin/
    ├── captive-portal-off.sh          # 守护进程
    └── captive-portal-off-watchdog.sh # 构建产物，勿手改
```
