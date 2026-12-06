# 项目文档

这个仓库的规矩都在这里。写新模块、改老模块、发版之前，按需读对应的那一份。

| 文档 | 什么时候看 |
| --- | --- |
| [模块开发规范](模块开发规范.md) | 新建模块、改脚本、加配置项。**硬性要求，check.ps1 会按这份查** |
| [发布流程](发布流程.md) | 打包、提交、打 tag、建 Release、NAS 同步 |
| [踩坑记录](踩坑记录.md) | 遇到诡异现象先来这里搜一遍，别重复踩 |

## 怎么用

```powershell
# 检查全部模块（不合规会报错并列出原因）
pwsh -File tools/check.ps1

# 检查单个模块
pwsh -File tools/check.ps1 -Only tv-mode

# 打包（建议先 check 再 build）
pwsh -File tools/build.ps1

# 查/更新已在连的手机上的模块（不存设备清单，见发布流程「设备清单不入库」）
pwsh -File tools/update-devices.ps1
pwsh -File tools/update-devices.ps1 -Update
```

新模块的起点是 `modules/_template/`：整目录复制一份，改名、改 `module.prop` 的 `id`，然后照着模板里的注释填。

## 三条底线

1. **脚本只用 `$MODDIR`，不写死路径**——模块目录名会变，写死就废。
2. **改过的状态要能还原**——`uninstall.sh` 必须把属性、组件、内核节点、USB 功能恢复到模块没装时的样子。
3. **没有真机日志不算做完**——"看起来应该行"不算证据。
