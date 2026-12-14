#Requires -RunAsAdministrator
<#
  QQ NT + LiteLoaderQQNT 1.4.1 + LuckyLillia installer

  Follows the official LiteLoaderQQNT README:
    1. Place dbghelp.dll (from QQNTFileVerifyPatch) next to QQ.exe
    2. Create app_launcher\LiteLoader.js in resources\app
    3. Patch resources\app\package.json main -> ./app_launcher/LiteLoader.js
    4. Extract LuckyLillia into LiteLoaderQQNT\plugins

  Run as Administrator. Rollback with uninstall-qq-onebot.ps1.
#>
$ErrorActionPreference = 'Stop'
$root     = 'C:\Program Files\Tencent\QQNT'
$versions = Join-Path $root 'versions'
$ws       = 'C:\Users\spring\Documents\deepseek-harness\default-workspace'
$pkg      = Join-Path $ws '_install-pkgs'
$backRoot = Join-Path $ws '_qqnt-backup'
$stamp    = Get-Date -Format 'yyyyMMdd-HHmmss'

function Step($m) { Write-Host ""; Write-Host ">>> $m" -ForegroundColor Cyan }
function Ok($m)   { Write-Host "    [OK] $m" -ForegroundColor Green }
function Warn($m) { Write-Host "    [!] $m" -ForegroundColor Yellow }

Step 'Check admin'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { throw 'Administrator required. Right-click -> Run as administrator.' }
Ok 'admin ok'

Step 'Locate active QQ version'
$cfg    = Get-Content (Join-Path $versions 'config.json') -Raw | ConvertFrom-Json
$cur    = $cfg.curVersion
$verDir = Join-Path $versions $cur
$appDir = Join-Path $verDir 'resources\app'
if (-not (Test-Path $appDir)) { throw "Missing resources\app: $appDir" }
Ok "version $cur"

Step 'Backup active version dir + package.json'
New-Item -ItemType Directory -Path $backRoot -Force | Out-Null
$dst = Join-Path $backRoot "ver-$cur-$stamp"
Copy-Item -Path $verDir -Destination $dst -Recurse -Force
Copy-Item (Join-Path $appDir 'package.json') (Join-Path $backRoot "package.json.bak-$stamp") -Force
Ok "backup -> $dst"

Step 'Stop running QQ'
$qq = Get-Process -Name QQ -ErrorAction SilentlyContinue
if ($qq) {
  $qq | ForEach-Object { try { $_.Kill(); $_.WaitForExit(3000) } catch {} }
  Start-Sleep -Seconds 2
  Ok "killed $($qq.Count) QQ process(es)"
} else { Ok 'QQ not running' }

Step 'Install dbghelp.dll (bypass QQNT file verification)'
$dbgSrc = Join-Path $pkg 'dbghelp_x64.dll'
if (-not (Test-Path $dbgSrc)) { throw "Missing package: $dbgSrc" }
Copy-Item $dbgSrc (Join-Path $root 'dbghelp.dll') -Force
Ok "dbghelp.dll -> $root"

Step 'Extract LiteLoaderQQNT'
$llDir = Join-Path $appDir 'LiteLoaderQQNT'
$llZip = Join-Path $pkg 'LiteLoaderQQNT.zip'
if (-not (Test-Path $llZip)) { throw "Missing package: $llZip" }
if (Test-Path $llDir) {
  $old = "$llDir.old-$stamp"
  Move-Item $llDir $old
  Warn "previous LiteLoader moved to $old"
}
Expand-Archive -Path $llZip -DestinationPath $llDir -Force
Ok "extracted -> $llDir"

Step 'Create app_launcher\LiteLoader.js'
$launcherDir = Join-Path $appDir 'app_launcher'
New-Item -ItemType Directory -Path $launcherDir -Force | Out-Null
$loaderJs = Join-Path $llDir 'src\main\runtime.js'
if (-not (Test-Path $loaderJs)) { throw "LiteLoader runtime not found: $loaderJs" }
$boot = 'require(String.raw`' + (Join-Path $llDir 'src\main\runtime.js') + '`)'
Set-Content -Path (Join-Path $launcherDir 'LiteLoader.js') -Value $boot -Encoding UTF8
Ok "launcher written"

Step 'Patch resources\app\package.json main'
$pkgJson = Join-Path $appDir 'package.json'
$j = Get-Content $pkgJson -Raw | ConvertFrom-Json
$j.main = './app_launcher/LiteLoader.js'
$j | ConvertTo-Json -Depth 20 | Set-Content $pkgJson -Encoding UTF8
Ok "main -> ./app_launcher/LiteLoader.js"

Step 'Install LuckyLillia plugin'
$plugins   = Join-Path $llDir 'plugins'
New-Item -ItemType Directory -Path $plugins -Force | Out-Null
$pluginDir = Join-Path $plugins 'LuckyLillia'
$lyZip     = Join-Path $pkg 'LuckyLillia.zip'
if (-not (Test-Path $lyZip)) { throw "Missing package: $lyZip" }
if (Test-Path $pluginDir) {
  $old = "$pluginDir.old-$stamp"
  Move-Item $pluginDir $old
  Warn "previous plugin moved to $old"
}
Expand-Archive -Path $lyZip -DestinationPath $pluginDir -Force
Ok "extracted -> $pluginDir"

Step 'Write LuckyLillia config (forward WS 3001)'
$dataDir  = Join-Path $llDir 'data'
$confDir  = Join-Path $dataDir 'llbot'
New-Item -ItemType Directory -Path $confDir -Force | Out-Null
$confFile = Join-Path $confDir 'llbot.json'
$conf = [ordered]@{
  websocketServer        = [ordered]@{ enable = $true;  host = '127.0.0.1'; port = 3001; token = '' }
  httpServer             = [ordered]@{ enable = $false; host = '127.0.0.1'; port = 3000; token = '' }
  reverseWebsocketServer = [ordered]@{ enable = $false; host = '127.0.0.1'; port = 8082; token = '' }
  autoStart = $true
}
$conf | ConvertTo-Json -Depth 10 | Set-Content $confFile -Encoding UTF8
Ok "config -> $confFile"

Step 'Done'
Write-Host ""
Write-Host "    Install complete." -ForegroundColor White
Write-Host "    Next: start QQ and log in as 2677408099." -ForegroundColor White
Write-Host "    Then check Settings pane for 'LiteLoaderQQNT' entry." -ForegroundColor White
Write-Host "    Tell me in DSH; I verify ws://127.0.0.1:3001 and wire Aurabot." -ForegroundColor White
Write-Host ""
Write-Host "    Rollback: uninstall-qq-onebot.ps1" -ForegroundColor White
