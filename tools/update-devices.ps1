# 批量检查 / 更新在连手机上的模块
#
# 设计原则：脚本里不存任何设备清单（IP、序列号、别名都不写死）。
#   - 设备来自 adb devices 现场枚举
#   - USB 连着的机器，现场查它的 wlan IP，连上无线后改用无线（避免 USB 功能切换把 adb 挤掉）
#   - 想给设备起好记的名字，写到 tools/devices.local.txt（已被 .gitignore 忽略，永不提交）
#
# 用法：
#   pwsh -File tools/update-devices.ps1                  # 只检查，列出哪些模块该更新
#   pwsh -File tools/update-devices.ps1 -Update          # 执行更新（有更新才重启）
#   pwsh -File tools/update-devices.ps1 -Update -Only begonia
#   pwsh -File tools/update-devices.ps1 -Update -NoReboot
#
# 前置：手机已 root、Magisk 可用；仓库根目录的 zip 是 build.ps1 产出的最新版。

param(
    [switch]$Update,
    [switch]$NoReboot,
    [string]$Only = '',
    [string]$AdbPath = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

# ---------- 找 adb ----------
function Resolve-Adb {
    if ($AdbPath) { return (Resolve-Path $AdbPath).Path }
    $cmd = Get-Command adb -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $candidates = @(
        "$env:USERPROFILE\Downloads\scrcpy-win64-v3.3.4\adb.exe",
        "$env:USERPROFILE\Downloads\platform-tools\adb.exe",
        "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe",
        'C:\platform-tools\adb.exe'
    )
    foreach ($c in $candidates) { if (Test-Path $c) { return $c } }
    throw '找不到 adb.exe，用 -AdbPath 指定（例如 -AdbPath "C:\xxx\adb.exe"）'
}
$adb = Resolve-Adb

# ---------- 本地别名（可选，不入库） ----------
$aliasFile = Join-Path $PSScriptRoot 'devices.local.txt'
$aliases = @{}
if (Test-Path $aliasFile) {
    Get-Content $aliasFile -Encoding utf8 | ForEach-Object {
        if ($_ -match '^\s*([^#=\s]+)\s*=\s*(\S+)\s*$') { $aliases[$matches[2]] = $matches[1] }
    }
}

# ---------- 仓库里的模块（期望版本） ----------
function Get-RepoModules {
    $list = @()
    Get-ChildItem (Join-Path $root 'modules') -Directory | Where-Object { -not $_.Name.StartsWith('_') } | ForEach-Object {
        $prop = Join-Path $_.FullName 'module.prop'
        if (-not (Test-Path $prop)) { return }
        $meta = @{}
        Get-Content $prop -Encoding utf8 | ForEach-Object {
            if ($_ -match '^\s*([A-Za-z0-9_]+)\s*=\s*(.*)$') { $meta[$matches[1]] = $matches[2].Trim() }
        }
        $zip = Join-Path $root ("{0}-{1}.zip" -f $_.Name, $meta['version'])
        $list += [pscustomobject]@{
            Dir         = $_.Name
            Id          = $meta['id']
            Version     = $meta['version']
            VersionCode = [int]$meta['versionCode']
            Zip         = $zip
            ZipReady    = (Test-Path $zip)
        }
    }
    return $list
}

# ---------- adb 小工具 ----------
function Get-Devices {
    (& $adb devices) | Select-String '^\S+\s+device$' | ForEach-Object { ($_.Line -split '\s+')[0] }
}

# serial → 机型名（从 adb devices -l 里取，省得再 shell 一次）
function Get-DeviceModels {
    $map = @{}
    (& $adb devices -l) | ForEach-Object {
        if ($_ -match '^(\S+)\s+device\b.*\bmodel:(\S+)') { $map[$matches[1]] = $matches[2] }
    }
    return $map
}

function Sh([string]$serial, [string]$cmd) {
    ((& $adb -s $serial shell "su -c `"$cmd`"" 2>&1) -join "`n")
}

# 设备上的模块清单：id|version|versionCode
$dumpScript = @'
for d in /data/adb/modules/*/; do
  p="$d/module.prop"
  [ -f "$p" ] || continue
  id=$(grep -m1 '^id=' "$p" | cut -d= -f2)
  v=$(grep -m1 '^version=' "$p" | cut -d= -f2)
  vc=$(grep -m1 '^versionCode=' "$p" | cut -d= -f2)
  [ -f "$d/disable" ] && dis=1 || dis=0
  echo "$id|$v|$vc|$dis"
done
'@

function Get-DeviceModules([string]$serial) {
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('dump_' + [guid]::NewGuid().ToString('N') + '.sh')
    [IO.File]::WriteAllText($tmp, ($dumpScript -replace "`r`n", "`n"))
    (& $adb -s $serial push $tmp /data/local/tmp/_dumpmods.sh 2>&1) | Out-Null
    Remove-Item $tmp -Force
    $out = ((& $adb -s $serial shell 'su -c "sh /data/local/tmp/_dumpmods.sh"' 2>&1) -join "`n")
    $mods = @()
    foreach ($line in ($out -split "`n")) {
        if ($line -match '^([^|]+)\|([^|]*)\|([^|]*)\|([^|]*)$') {
            $mods += [pscustomobject]@{
                Id = $matches[1].Trim(); Version = $matches[2].Trim()
                VersionCode = ($matches[3].Trim() -as [int]); Disabled = ($matches[4].Trim() -eq '1')
            }
        }
    }
    return $mods
}

# USB 设备现场查无线 IP 并切换；返回实际使用的 serial
function Switch-ToWireless([string]$serial) {
    if ($serial -match ':') { return $serial }
    $ip = (Sh $serial "ip -4 addr show wlan0 2>/dev/null | grep -o 'inet [0-9.]*' | head -1 | cut -d' ' -f2").Trim()
    if (-not $ip) { return $serial }
    $target = "$ip`:5555"
    if ((Get-Devices) -contains $target) { return $target }
    & $adb connect $target | Out-Null
    Start-Sleep 2
    if ((Get-Devices) -contains $target) {
        Write-Host ("    · 已切到无线 {0}" -f $target) -ForegroundColor DarkGray
        return $target
    }
    return $serial
}

# ---------- 主流程 ----------
$repo = Get-RepoModules
$missing = $repo | Where-Object { -not $_.ZipReady }
if ($missing) {
    Write-Host ("这些模块还没打包，先跑 tools/build.ps1：" + (($missing | ForEach-Object Dir) -join ', ')) -ForegroundColor Yellow
}

$devices = Get-Devices
if (-not $devices) { throw '没有在连的设备（adb devices 为空）' }

$models = Get-DeviceModels
$plan = @()
$skip = @{}   # USB 切到无线后，同一台机器的无线地址不再重复处理

# 先处理 USB（没有 ":" 的），再处理网络地址，避免同一台机器被算两遍
$devices = @($devices | Where-Object { $_ -notmatch ':' }) + @($devices | Where-Object { $_ -match ':' })

foreach ($serial in $devices) {
    if ($skip.ContainsKey($serial)) { continue }

    $label = if ($aliases.ContainsKey($serial)) { $aliases[$serial] } else { $serial }
    if ($Only -and ($label -ne $Only) -and ($serial -ne $Only)) { continue }

    $model = $models[$serial]
    if (-not $model) { $model = (((& $adb -s $serial shell getprop ro.product.model 2>$null) -join '')).Trim() }
    Write-Host ""
    Write-Host ("=== {0}  {1}" -f $label, $model) -ForegroundColor Cyan

    $useSerial = Switch-ToWireless $serial
    if ($useSerial -ne $serial) { $skip[$useSerial] = 1 }
    $installed = Get-DeviceModules $useSerial
    if (-not $installed) { Write-Host '    ! 读不到模块列表（root 不可用？）' -ForegroundColor Red; continue }

    $todo = @()
    foreach ($m in $installed) {
        $want = $repo | Where-Object { $_.Id -eq $m.Id } | Select-Object -First 1
        if (-not $want) { continue }   # 第三方模块，不动
        if (-not $want.ZipReady) { continue }
        $state = if ($m.Disabled) { '已禁用' } else { '' }
        if (($m.VersionCode -as [int]) -lt $want.VersionCode) {
            Write-Host ("    ↑ {0,-16} {1} → {2}  {3}" -f $m.Id, $m.Version, $want.Version, $state)
            $todo += $want
        } else {
            Write-Host ("    = {0,-16} {1} 已是最新 {2}" -f $m.Id, $m.Version, $state)
        }
    }

    if ($todo.Count -gt 0) { $plan += [pscustomobject]@{ Serial = $useSerial; Label = $label; Modules = $todo } }
}

if ($plan.Count -eq 0) {
    Write-Host ""
    Write-Host '全部已是最新，无需更新。' -ForegroundColor Green
    exit 0
}

if (-not $Update) {
    Write-Host ""
    Write-Host ('待更新：{0} 台设备 / {1} 个模块。加 -Update 执行。' -f $plan.Count, (($plan | ForEach-Object { $_.Modules.Count }) | Measure-Object -Sum).Sum) -ForegroundColor Yellow
    exit 0
}

# 执行安装
foreach ($p in $plan) {
    Write-Host ""
    Write-Host ("=== 更新 {0}" -f $p.Label) -ForegroundColor Cyan
    foreach ($m in $p.Modules) {
        & $adb -s $p.Serial push $m.Zip "/data/local/tmp/$($m.Dir).zip" | Out-Null
        $o = (& $adb -s $p.Serial shell "su -c 'magisk --install-module /data/local/tmp/$($m.Dir).zip'" 2>&1) -join "`n"
        $ok = $o -match '- Done'
        Write-Host ("    {0} {1} → {2}" -f $(if ($ok) { '✓' } else { '×' }), $m.Id, $m.Version) -ForegroundColor $(if ($ok) { 'Green' } else { 'Red' })
        if (-not $ok) { Write-Host $o -ForegroundColor DarkGray }
    }
}

if ($NoReboot) {
    Write-Host ""
    Write-Host '已安装但未重启。Magisk 的 CLI 安装要重启才生效。' -ForegroundColor Yellow
    exit 0
}

# 重启并复核
$serials = $plan | ForEach-Object Serial
foreach ($s in $serials) { & $adb -s $s reboot | Out-Null }
Write-Host ""
Write-Host '已触发重启，等待回来…' -ForegroundColor DarkGray
Start-Sleep 80
foreach ($s in $serials) {
    & $adb -s $s wait-for-device 2>$null | Out-Null
}
Start-Sleep 30

foreach ($p in $plan) {
    $s = $p.Serial
    if (-not ((Get-Devices) -contains $s)) { & $adb connect $s | Out-Null; Start-Sleep 2 }
    Write-Host ""
    Write-Host ("=== 复核 {0}" -f $p.Label) -ForegroundColor Cyan
    $installed = Get-DeviceModules $s
    foreach ($m in $p.Modules) {
        $now = $installed | Where-Object { $_.Id -eq $m.Id } | Select-Object -First 1
        $ok = ($now -and ($now.VersionCode -ge $m.VersionCode))
        Write-Host ("    {0} {1} 现在 {2}" -f $(if ($ok) { '✓' } else { '×' }), $m.Id, $(if ($now) { $now.Version } else { '读不到' })) -ForegroundColor $(if ($ok) { 'Green' } else { 'Red' })
    }
}
