#Requires -RunAsAdministrator
<#
  Rollback QQ NT to pre-install state (undo install-qq-onebot.ps1).
  Run as Administrator.
#>
$ErrorActionPreference = 'Stop'
$root     = 'C:\Program Files\Tencent\QQNT'
$versions = Join-Path $root 'versions'
$ws       = 'C:\Users\spring\Documents\deepseek-harness\default-workspace'
$backRoot = Join-Path $ws '_qqnt-backup'

function Step($m) { Write-Host ""; Write-Host ">>> $m" -ForegroundColor Cyan }
function Ok($m)   { Write-Host "    [OK] $m" -ForegroundColor Green }

Step 'Check admin'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { throw 'Administrator required. Right-click -> Run as administrator.' }

Step 'Stop QQ'
Get-Process -Name QQ -ErrorAction SilentlyContinue | ForEach-Object { try { $_.Kill(); $_.WaitForExit(3000) } catch {} }
Start-Sleep -Seconds 2
Ok 'QQ stopped'

Step 'Restore package.json'
$pkgBak = Get-ChildItem $backRoot -Filter 'package.json.bak-*' -ErrorAction SilentlyContinue |
          Sort-Object LastWriteTime -Descending | Select-Object -First 1
if ($pkgBak) {
  $cfg = Get-Content (Join-Path $versions 'config.json') -Raw | ConvertFrom-Json
  Copy-Item $pkgBak.FullName (Join-Path $versions "$($cfg.curVersion)\resources\app\package.json") -Force
  Ok "restored from $($pkgBak.Name)"
} else { Ok 'no package.json backup found' }

Step 'Remove injection files'
$cfg = Get-Content (Join-Path $versions 'config.json') -Raw | ConvertFrom-Json
$appDir = Join-Path $versions "$($cfg.curVersion)\resources\app"
foreach ($p in @(
  (Join-Path $root 'dbghelp.dll'),
  (Join-Path $appDir 'app_launcher\LiteLoader.js'),
  (Join-Path $appDir 'LiteLoaderQQNT')
)) {
  if (Test-Path $p) {
    Remove-Item $p -Recurse -Force -ErrorAction SilentlyContinue
    Ok "removed $p"
  }
}
$launcherDir = Join-Path $appDir 'app_launcher'
if ((Test-Path $launcherDir) -and -not (Get-ChildItem $launcherDir -Force -ErrorAction SilentlyContinue)) {
  Remove-Item $launcherDir -Force -ErrorAction SilentlyContinue
}

Step 'Done'
Write-Host "    Rollback complete. Start QQ normally." -ForegroundColor White
