# 把 modules/<name>/ 打包成仓库根目录的 <name>-<version>.zip
# 用法：pwsh -File tools/build.ps1
#
# 打包前会先用 modules/_common/watchdog.sh.tpl 渲染出各模块的
# bin/<name>-watchdog.sh（带看门狗的模块才会生成），所以这份脚本只有一份源码，
# 各模块里的副本是构建产物，不要手改（改了下次打包会被覆盖）。
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

$root = Split-Path -Parent $PSScriptRoot
$modRoot = Join-Path $root 'modules'
$tpl = Join-Path $modRoot '_common\watchdog.sh.tpl'

function Get-ZipSignature([string]$path) {
    $z = [System.IO.Compression.ZipFile]::OpenRead($path)
    try {
        $lines = foreach ($e in ($z.Entries | Sort-Object FullName)) {
            $s = $e.Open()
            try {
                $sha = [System.Security.Cryptography.SHA256]::Create()
                try { $hash = $sha.ComputeHash($s) } finally { $sha.Dispose() }
                "{0}:{1}" -f $e.FullName, ([BitConverter]::ToString($hash))
            } finally { $s.Dispose() }
        }
        return ($lines -join "`n")
    } finally { $z.Dispose() }
}

Get-ChildItem $modRoot -Directory | ForEach-Object {
    $dir = $_.FullName
    # 下划线开头是公共资源目录，不打包
    if ($_.Name.StartsWith('_')) { return }

    $prop = Join-Path $dir 'module.prop'
    if (-not (Test-Path $prop)) { Write-Host "skip $($_.Name): no module.prop"; return }

    # ---- 渲染看门狗 ----
    $svc = Join-Path $dir 'service.sh'
    $needsWatchdog = (Test-Path $svc) -and (Select-String -Path $svc -Pattern '-watchdog\.sh' -Quiet)
    if ($needsWatchdog) {
        if (-not (Test-Path $tpl)) { throw "缺少模板 modules/_common/watchdog.sh.tpl，无法生成 $($_.Name) 的看门狗" }

        # 默认：守护进程名与日志/配置/pid 都按模块目录名推导；
        # 名字不一致的模块（如 usb-rndis-auto → bin/usb-rndis-watch.sh）在模块目录放 watchdog.env 覆盖
        $vars = [ordered]@{
            DAEMON_FILE    = "$($_.Name).sh"
            DAEMON_PATTERN = "$($_.Name).sh"
            LOG            = "/data/adb/$($_.Name).log"
            PIDF           = "/data/adb/$($_.Name).pid"
            WD_PID         = "/data/adb/$($_.Name).wd.pid"
            CONF           = "/data/adb/$($_.Name).conf"
        }
        $envFile = Join-Path $dir 'watchdog.env'
        if (Test-Path $envFile) {
            Get-Content $envFile -Encoding utf8 | ForEach-Object {
                if ($_ -match '^\s*([A-Za-z0-9_]+)\s*=\s*(.+?)\s*$') { $vars[$matches[1]] = $matches[2] }
            }
        }

        $text = ([IO.File]::ReadAllText($tpl) -replace "`r`n", "`n").Replace('__NAME__', $_.Name)
        foreach ($k in $vars.Keys) { $text = $text.Replace("__${k}__", $vars[$k]) }
        $binDir = Join-Path $dir 'bin'
        if (-not (Test-Path $binDir)) { New-Item -ItemType Directory $binDir | Out-Null }
        $out = Join-Path $binDir ("{0}-watchdog.sh" -f $_.Name)
        $old = if (Test-Path $out) { ([IO.File]::ReadAllText($out) -replace "`r`n", "`n") } else { $null }
        if ($old -ne $text) {
            [IO.File]::WriteAllText($out, $text, (New-Object System.Text.UTF8Encoding($false)))
            Write-Host ("rendered {0}  （来自模板，勿手改）" -f (Split-Path $out -Leaf))
        }
    }

    $meta = @{}
    Get-Content $prop -Encoding utf8 | ForEach-Object {
        if ($_ -match '^\s*([A-Za-z0-9_]+)\s*=\s*(.*)$') { $meta[$matches[1]] = $matches[2].Trim() }
    }
    $ver = $meta['version']
    if (-not $ver) { $ver = 'v1.0' }
    $zip = Join-Path $root ("{0}-{1}.zip" -f $_.Name, $ver)

    # 先打到临时文件，内容没变就不覆盖已有 zip，避免无意义的改动和重复上传
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ("{0}.zip" -f [guid]::NewGuid().ToString('N'))
    [System.IO.Compression.ZipFile]::CreateFromDirectory($dir, $tmp, [System.IO.Compression.CompressionLevel]::Optimal, $false)

    if ((Test-Path $zip) -and ((Get-ZipSignature $zip) -eq (Get-ZipSignature $tmp))) {
        Remove-Item $tmp -Force
        Write-Host ("unchanged {0}" -f (Split-Path $zip -Leaf))
        return
    }

    Move-Item $tmp $zip -Force
    Write-Host ("built {0}  {1} bytes" -f (Split-Path $zip -Leaf), (Get-Item $zip).Length)
}
