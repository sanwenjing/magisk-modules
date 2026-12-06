# 按 docs/模块开发规范.md 里的 [必检] 条目检查所有模块
# 用法：
#   pwsh -File tools/check.ps1              # 全部
#   pwsh -File tools/check.ps1 -Only tv-mode
# 有不合规项就返回 1，配合 build.ps1 使用：先 check 再 build。

param(
    [string]$Only = ''
)

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$modRoot = Join-Path $root 'modules'
$readme = Join-Path $root 'README.md'
$readmeText = if (Test-Path $readme) { [IO.File]::ReadAllText($readme) } else { '' }

$fail = New-Object System.Collections.Generic.List[string]
$warn = New-Object System.Collections.Generic.List[string]
$checked = 0

function Add-Fail([string]$mod, [string]$msg) { $script:fail.Add("[$mod] $msg") }
function Add-Warn([string]$mod, [string]$msg) { $script:warn.Add("[$mod] $msg") }

# 只检查脚本与配置类文本的换行；md 不强制
$lfExt = @('.sh', '.prop', '.sample', '.conf')

Get-ChildItem $modRoot -Directory | Sort-Object Name | ForEach-Object {
    $name = $_.Name
    if ($name.StartsWith('_')) { return }
    if ($Only -and $name -ne $Only) { return }
    $checked++

    $dir = $_.FullName
    $propPath = Join-Path $dir 'module.prop'

    # ---- 1. module.prop ----
    if (-not (Test-Path $propPath)) {
        Add-Fail $name '缺 module.prop'
        return
    }
    $meta = @{}
    Get-Content $propPath -Encoding utf8 | ForEach-Object {
        if ($_ -match '^\s*([A-Za-z0-9_]+)\s*=\s*(.*)$') { $meta[$matches[1]] = $matches[2].Trim() }
    }
    foreach ($k in 'id', 'name', 'version', 'versionCode', 'author', 'description') {
        if ([string]::IsNullOrWhiteSpace($meta[$k])) { Add-Fail $name "module.prop 缺 $k" }
    }
    $id = $meta['id']
    if ($id) {
        if ($id -cnotmatch '^[a-z0-9_]+$') { Add-Fail $name "id='$id' 只能用 a-z0-9_" }
        $normId = $id.Replace('_', '')
        $normDir = $name.Replace('-', '').Replace('_', '')
        if ($normId -ne $normDir) { Add-Fail $name "id='$id' 与目录名 '$name' 不匹配（去分隔符后应相同）" }
        elseif ($id -ne $name.Replace('-', '_')) { Add-Warn $name "id='$id' 与约定形式 '$($name.Replace('-','_'))' 不同（历史模块可保留）" }
    }
    if ($meta['versionCode'] -and $meta['versionCode'] -notmatch '^\d+$') { Add-Fail $name 'versionCode 必须是整数' }

    # ---- 2. 必备文件 ----
    foreach ($f in 'uninstall.sh', 'README.md') {
        if (-not (Test-Path (Join-Path $dir $f))) { Add-Fail $name "缺 $f" }
    }
    if (-not (Test-Path (Join-Path $dir 'service.sh')) -and -not (Test-Path (Join-Path $dir 'post-fs-data.sh'))) {
        Add-Fail $name 'service.sh 和 post-fs-data.sh 都没有，模块装上什么都不做'
    }

    # ---- 3. 换行 ----
    Get-ChildItem $dir -Recurse -File | ForEach-Object {
        if ($lfExt -notcontains $_.Extension.ToLower()) { return }
        $bytes = [IO.File]::ReadAllBytes($_.FullName)
        if ($bytes -contains 13) { Add-Fail $name "$($_.FullName.Replace($dir, '')) 含 CRLF，必须是 LF" }
    }

    # ---- 4. 禁止硬编码模块目录 ----
    Get-ChildItem $dir -Recurse -File -Filter *.sh | ForEach-Object {
        $rel = $_.FullName.Replace($dir, '')
        if ((Select-String -Path $_.FullName -Pattern '/data/adb/modules/' -Quiet) -and ($_.Name -ne 'customize.sh')) {
            Add-Fail $name "$rel 里硬编码了 /data/adb/modules/，请用 `$MODDIR"
        }
    }

    # ---- 5. service.sh：有守护进程就要 setsid + 看门狗 ----
    $svcPath = Join-Path $dir 'service.sh'
    if (Test-Path $svcPath) {
        $svc = [IO.File]::ReadAllText($svcPath)
        $hasDaemon = $svc -match 'bin/[A-Za-z0-9_.-]+\.sh'
        if ($hasDaemon) {
            if ($svc -notmatch 'setsid') { Add-Fail $name 'service.sh 起守护进程没用 setsid，进程会被挂断' }
            if ($svc -notmatch '-watchdog\.sh') { Add-Fail $name 'service.sh 没启动看门狗' }
        }
    }

    # ---- 6. 守护进程：cmdline 校验 + disable + ENABLE + load_conf + 收尾 ----
    # 只检查 service.sh 真正拉起的那个脚本，bin/ 下的辅助脚本（如 xxx-ctl.sh）不套这套规则
    $daemons = @()
    foreach ($svcName in 'service.sh', 'post-fs-data.sh') {
        $p = Join-Path $dir $svcName
        if (-not (Test-Path $p)) { continue }
        $t = [IO.File]::ReadAllText($p)
        [regex]::Matches($t, 'bin/([A-Za-z0-9_.-]+\.sh)') | ForEach-Object {
            $n = $_.Groups[1].Value
            if ($n -notlike '*-watchdog.sh' -and $daemons -notcontains $n) { $daemons += $n }
        }
    }
    foreach ($n in $daemons) {
        $dp = Join-Path $dir "bin/$n"
        if (-not (Test-Path $dp)) { Add-Fail $name "service.sh 拉起的 bin/$n 不存在"; continue }
        $t = [IO.File]::ReadAllText($dp)
        # 只把“常驻循环 + pid 锁”的脚本当守护进程；一次性辅助脚本（如 xxx-ctl.sh）不套这套规则
        if (($t -notmatch 'while true') -or ($t -notmatch 'PID')) { continue }
        if ($t -notmatch 'cmdline') { Add-Fail $name "$n 没校验 /proc/<pid>/cmdline（PID 复用会误判）" }
        if ($t -notmatch 'disable') { Add-Fail $name "$n 没识别 Magisk 的 disable 标记" }
        if ($t -notmatch 'ENABLE')   { Add-Fail $name "$n 没识别 ENABLE=0" }
        if ($t -notmatch 'load_conf') { Add-Fail $name "$n 没有 load_conf()，改配置要重启才生效" }
        if ($t -notmatch 'cleanup|shutdown|check_stop') { Add-Fail $name "$n 没有收尾函数（停用时要还原本模块改过的状态）" }
    }

    # ---- 7. 有 conf 就要有 sample ----
    $refsConf = Get-ChildItem $dir -Recurse -File -Filter *.sh |
        Select-String -Pattern '/data/adb/[A-Za-z0-9_.-]+\.conf' |
        ForEach-Object { $_.Matches[0].Value } | Select-Object -Unique
    if ($refsConf) {
        $samples = @(Get-ChildItem $dir -Filter '*.conf.sample')
        if ($samples.Count -eq 0) { Add-Fail $name "脚本引用了 $($refsConf -join ',')，但没有 *.conf.sample" }
        else {
            $sampleText = ($samples | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }) -join "`n"
            if ($sampleText -notmatch '(?m)^ENABLE=') { Add-Fail $name 'conf.sample 里没有 ENABLE' }
        }
    }

    # ---- 8. zip 名与版本一致，且只留一个 ----
    $ver = $meta['version']
    if ($ver) {
        $expect = "$name-$ver.zip"
        $zips = @(Get-ChildItem $root -Filter "$name-*.zip")
        if ($zips.Count -eq 0) { Add-Warn $name "根目录还没有 $expect（跑一次 build.ps1）" }
        else {
            if ($zips.Count -gt 1) { Add-Fail $name "根目录有多个包：$(($zips | ForEach-Object Name) -join ', ')" }
            foreach ($z in $zips) {
                if ($z.Name -ne $expect) { Add-Fail $name "zip 名 $($z.Name) 与 module.prop 版本不符，应为 $expect" }
            }
        }
        # ---- 9. 根 README 里要出现这个 zip ----
        if ($readmeText -notmatch [regex]::Escape($expect)) { Add-Fail $name "根 README 的文件表里没有 $expect" }
    }
}

Write-Host ""
Write-Host ("检查了 {0} 个模块" -f $checked)

if ($warn.Count -gt 0) {
    Write-Host ""
    Write-Host "提示（不阻断）：" -ForegroundColor Yellow
    $warn | ForEach-Object { Write-Host "  · $_" -ForegroundColor Yellow }
}

if ($fail.Count -gt 0) {
    Write-Host ""
    Write-Host ("不合规 {0} 项：" -f $fail.Count) -ForegroundColor Red
    $fail | ForEach-Object { Write-Host "  × $_" -ForegroundColor Red }
    Write-Host ""
    Write-Host "参照 docs/模块开发规范.md 修完再打包。" -ForegroundColor Red
    exit 1
}

Write-Host "全部通过。" -ForegroundColor Green
exit 0
