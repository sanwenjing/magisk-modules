# 把 tools/hooks/ 下的钩子安装到 .git/hooks
# 用法：pwsh -File tools/install-hooks.ps1
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$src = Join-Path $PSScriptRoot 'hooks'
$dst = Join-Path $root '.git\hooks'

if (-not (Test-Path $dst)) { throw "找不到 $dst，这里不是 git 仓库？" }

Get-ChildItem $src -File | ForEach-Object {
    $target = Join-Path $dst $_.Name
    Copy-Item $_.FullName $target -Force
    Write-Host "installed $($_.Name)"
}

$bash = 'C:\Program Files\Git\bin\bash.exe'
if (Test-Path $bash) {
    & $bash -c "cd '$(($root -replace '\\','/'))' && for f in .git/hooks/*; do [ -f `"`$f`" ] && chmod +x `"`$f`"; done" 2>$null
    Write-Host "已设置可执行权限"
}

Write-Host "钩子安装完成，下次 git commit 时会自动同步模块 zip 到 NAS 共享目录"
