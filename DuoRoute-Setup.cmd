<# :
@echo off
rem Duo Route: installs the addon and keeps it up to date.
rem It only downloads from the GitHub page below and only changes the DuoRoute addon folder.
title Duo Route
if not defined DUOROUTE_HOME set "DUOROUTE_HOME=%LOCALAPPDATA%\DuoRouteUpdater"
if not exist "%DUOROUTE_HOME%" mkdir "%DUOROUTE_HOME%"
copy /y "%~f0" "%DUOROUTE_HOME%\updater.ps1" >nul
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%DUOROUTE_HOME%\updater.ps1" %*
set "RESULT=%ERRORLEVEL%"
echo.
if not defined DUOROUTE_NOPAUSE pause
exit /b %RESULT%
#>
param(
  [switch]$Quiet,       # used at Windows sign-in: no window, wait for WoW to close
  [string]$AddOns,      # AddOns folder, if it can't be found automatically
  [string]$Api = 'https://api.github.com/repos/clay9992323/DuoRoute/releases/latest',
  [string]$From = 'https://github.com/clay9992323/DuoRoute/releases/download/',
  [switch]$NoStartup
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem
$base = $PSScriptRoot
$log = Join-Path $base 'log.txt'
$saved = Join-Path $base 'addons-folder.txt'

function Say($text) {
  Write-Host $text
  Add-Content -LiteralPath $log -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm') + '  ' + $text) -Encoding UTF8
}

function Find-AddOns {
  if ($AddOns) { return $AddOns }
  if (Test-Path -LiteralPath $saved) {
    $s = (Get-Content -LiteralPath $saved -Raw -Encoding UTF8).Trim()
    if ($s -and (Test-Path -LiteralPath $s)) { return $s }
  }
  $roots = @()
  foreach ($k in 'HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft', 'HKLM:\SOFTWARE\Blizzard Entertainment\World of Warcraft') {
    $v = Get-ItemProperty -Path $k -ErrorAction SilentlyContinue
    if ($v -and $v.InstallPath) { $roots += $v.InstallPath.TrimEnd('\'); $roots += (Split-Path $v.InstallPath.TrimEnd('\')) }
  }
  foreach ($d in [IO.DriveInfo]::GetDrives()) {
    if ($d.DriveType -ne 'Fixed' -or -not $d.IsReady) { continue }
    foreach ($p in 'Program Files (x86)\World of Warcraft', 'Program Files\World of Warcraft', 'World of Warcraft', 'Games\World of Warcraft') { $roots += ($d.Name + $p) }
  }
  foreach ($r in $roots) {
    if ($r -and (Test-Path -LiteralPath "$r\_forever_")) { return "$r\_forever_\Interface\AddOns" }
  }
  if ($Quiet) { return $null }
  Add-Type -AssemblyName System.Windows.Forms
  $pick = New-Object System.Windows.Forms.FolderBrowserDialog
  $pick.Description = 'Choose the _forever_ folder inside your World of Warcraft folder'
  if ($pick.ShowDialog() -eq 'OK' -and (Split-Path $pick.SelectedPath -Leaf) -eq '_forever_') { return "$($pick.SelectedPath)\Interface\AddOns" }
  return $null
}

function Get-Installed($folder) {
  $toc = Join-Path $folder 'DuoRoute.toc'
  if (-not (Test-Path -LiteralPath $toc)) { return $null }
  $m = Select-String -LiteralPath $toc -Pattern '^## Version:\s*(\S+)' | Select-Object -First 1
  if ($m) { return $m.Matches[0].Groups[1].Value }
  return 'unknown'
}

function Test-WowOpen($game) {
  foreach ($p in Get-Process -Name 'Wow', 'WowB', 'WowT', 'WowClassic' -ErrorAction SilentlyContinue) {
    $path = $null
    try { $path = $p.Path } catch { }
    if (-not $path -or $path.StartsWith($game + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
  }
  return $false
}

# Look at every file in the download before any of it is used.
function Test-Zip($file) {
  $zip = [IO.Compression.ZipFile]::OpenRead($file)
  try {
    $names = @($zip.Entries | ForEach-Object { $_.FullName })
    foreach ($n in $names) {
      if ($n -notmatch '^DuoRoute/([A-Za-z0-9_-]+/)*([A-Za-z0-9_-]+\.(lua|toc|tga))?$') { throw "The download has an unexpected file: $n" }
    }
    foreach ($need in 'DuoRoute/DuoRoute.toc', 'DuoRoute/DuoRoute.lua', 'DuoRoute/Data.lua') {
      if ($names -notcontains $need) { throw "The download is missing $need" }
    }
    if (($zip.Entries | Measure-Object Length -Sum).Sum -gt 50MB) { throw 'The download is much bigger than it should be.' }
  } finally { $zip.Dispose() }
}

function Update-Addon {
  $dir = Find-AddOns
  if (-not $dir) { throw 'Could not find World of Warcraft Forever on this PC.' }
  $game = Split-Path (Split-Path $dir)
  if (-not (Test-Path -LiteralPath $game)) { throw "This folder does not exist: $game" }
  if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
  if (-not $AddOns) { Set-Content -LiteralPath $saved -Value $dir -Encoding UTF8 }
  $target = Join-Path $dir 'DuoRoute'

  $release = $null
  $tries = if ($Quiet) { 6 } else { 2 }   # the internet may not be ready right after sign-in
  for ($i = 1; -not $release; $i++) {
    try { $release = Invoke-RestMethod -Uri $Api -Headers @{ 'User-Agent' = 'DuoRouteUpdater' } -UseBasicParsing -TimeoutSec 30 }
    catch { if ($i -ge $tries) { throw "Could not reach GitHub. $($_.Exception.Message)" }; Start-Sleep -Seconds $(if ($Quiet) { 20 } else { 2 }) }
  }
  $new = "$($release.tag_name)" -replace '^v', ''
  if ((Get-Installed $target) -eq $new) { Say "Duo Route $new is installed and up to date."; return }
  $asset = $release.assets | Where-Object { $_.name -eq 'DuoRoute.zip' } | Select-Object -First 1
  if (-not $asset -or -not "$($asset.browser_download_url)".StartsWith($From)) { throw 'The latest release has no addon file.' }

  $work = Join-Path $base ('work-' + $PID)
  New-Item -ItemType Directory -Path $work -Force | Out-Null
  try {
    $zip = Join-Path $work 'DuoRoute.zip'
    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip -UseBasicParsing -TimeoutSec 120
    if ("$($asset.digest)" -like 'sha256:*' -and (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $asset.digest.Substring(7)) { throw 'The download was damaged. Try again.' }
    Test-Zip $zip
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, (Join-Path $work 'out'))
    $fresh = Join-Path $work 'out\DuoRoute'
    if ((Get-Installed $fresh) -ne $new) { throw 'The download does not match its version number.' }

    if (Test-WowOpen $game) {
      Say "Version $new is ready. Close WoW and it will install by itself."
      while (Test-WowOpen $game) { Start-Sleep -Seconds 5 }
      Start-Sleep -Seconds 2
    }
    # Put the new copy beside the old one, then swap, so a failure never leaves half an addon.
    $next = Join-Path $dir 'DuoRoute.new'; $old = Join-Path $dir 'DuoRoute.old'
    foreach ($p in $next, $old) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force } }
    Copy-Item -LiteralPath $fresh -Destination $next -Recurse
    $had = Test-Path -LiteralPath $target
    if ($had) { Rename-Item -LiteralPath $target -NewName 'DuoRoute.old' }
    try { Rename-Item -LiteralPath $next -NewName 'DuoRoute' }
    catch { if ($had) { Rename-Item -LiteralPath $old -NewName 'DuoRoute' }; throw }
    if ($had) { Remove-Item -LiteralPath $old -Recurse -Force }
    Say "Duo Route $new is installed."
  } finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

function Add-Startup {
  $link = Join-Path ([Environment]::GetFolderPath('Startup')) 'Duo Route Updater.lnk'
  $s = (New-Object -ComObject WScript.Shell).CreateShortcut($link)
  $s.TargetPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
  $s.Arguments = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Quiet"
  $s.WorkingDirectory = $base
  $s.WindowStyle = 7
  $s.Description = 'Checks for a new version of the Duo Route addon'
  $s.Save()
  Say 'It will check for updates each time you sign in to Windows.'
}

$lock = New-Object Threading.Mutex($false, 'DuoRouteUpdater')
$mine = $false
try {
  try { $mine = $lock.WaitOne(0) } catch [Threading.AbandonedMutexException] { $mine = $true }
  if (-not $mine) { Write-Host 'An update is already waiting for WoW to close.'; exit 0 }
  if ((Test-Path -LiteralPath $log) -and (Get-Item -LiteralPath $log).Length -gt 200KB) { Remove-Item -LiteralPath $log }
  Update-Addon
  if (-not $Quiet -and -not $NoStartup) { Add-Startup }
  exit 0
} catch {
  Say "Something went wrong: $($_.Exception.Message)"
  exit 1
} finally { if ($mine) { $lock.ReleaseMutex() } }
