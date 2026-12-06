# 把 modules/<name>/ 打包成仓库根目录的 <name>-<version>.zip
# 用法：pwsh -File tools/build.ps1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

$root = Split-Path -Parent $PSScriptRoot
$modRoot = Join-Path $root 'modules'

Get-ChildItem $modRoot -Directory | ForEach-Object {
    $dir = $_.FullName
    $prop = Join-Path $dir 'module.prop'
    if (-not (Test-Path $prop)) { Write-Host "skip $($_.Name): no module.prop"; return }

    $meta = @{}
    Get-Content $prop -Encoding utf8 | ForEach-Object {
        if ($_ -match '^\s*([A-Za-z0-9_]+)\s*=\s*(.*)$') { $meta[$matches[1]] = $matches[2].Trim() }
    }
    $ver = $meta['version']
    if (-not $ver) { $ver = 'v1.0' }
    $zip = Join-Path $root ("{0}-{1}.zip" -f $_.Name, $ver)

    if (Test-Path $zip) { Remove-Item $zip -Force }
    [System.IO.Compression.ZipFile]::CreateFromDirectory($dir, $zip, [System.IO.Compression.CompressionLevel]::Optimal, $false)
    Write-Host ("built {0}  {1} bytes" -f (Split-Path $zip -Leaf), (Get-Item $zip).Length)
}
