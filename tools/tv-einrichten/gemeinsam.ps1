# Gemeinsame Funktionen für entruempeln.ps1 und rueckgaengig.ps1 (Windows PowerShell 5.1+)
# 'Continue': adb writes harmless status lines to stderr, which 'Stop' would turn into aborts.
$ErrorActionPreference = 'Continue'
$script:Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:BackupDir = Join-Path $script:Here 'rueckgaengig-daten'
$script:Backup = $null
$ProgressPreference = 'SilentlyContinue'  # PowerShell 5.1 downloads are very slow with a progress bar

function Remember([string]$Line) {
  if (-not $script:Backup) {
    New-Item -ItemType Directory -Force -Path $script:BackupDir | Out-Null
    $script:Backup = Join-Path $script:BackupDir ('aenderungen-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
  }
  Add-Content -Path $script:Backup -Value $Line -Encoding UTF8
}

function Step([string]$Text) { Write-Host ''; Write-Host $Text -ForegroundColor Cyan }

function Ask-YesNo([string]$Question, [bool]$Default) {
  $hint = if ($Default) { '[J/n]' } else { '[j/N]' }
  while ($true) {
    $a = (Read-Host "$Question $hint").Trim().ToLower()
    if ($a -eq '') { return $Default }
    if ($a -in @('j', 'ja', 'y', 'yes')) { return $true }
    if ($a -in @('n', 'nein', 'no')) { return $false }
  }
}

function Find-Adb {
  $local = Join-Path $script:Here 'platform-tools\adb.exe'
  if (Test-Path $local) { return $local }
  $cmd = Get-Command adb -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  Write-Host ''
  Write-Host 'ADB (Google Platform-Tools) fehlt auf diesem PC.'
  if (-not (Ask-YesNo 'Jetzt mit winget installieren?' $true)) { throw 'Ohne ADB geht es nicht.' }
  winget install --id Google.PlatformTools -e --accept-source-agreements --accept-package-agreements | Out-Host
  $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
  $cmd = Get-Command adb -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  throw 'ADB wurde nicht gefunden. Platform-Tools von https://developer.android.com/tools/releases/platform-tools laden, als Ordner "platform-tools" hierher entpacken und neu starten.'
}

# Runs adb against the chosen TV and returns trimmed text output.
function Invoke-Adb {
  $out = & $script:Adb -s $script:Serial @args 2>&1 | Out-String
  return $out.Trim()
}

function Connect-Tv {
  $script:Adb = Find-Adb
  & $script:Adb start-server | Out-Null
  $ready = @(& $script:Adb devices | Select-String -Pattern '^(\S+)\s+device$' | ForEach-Object { $_.Matches[0].Groups[1].Value })
  if ($ready.Count -eq 1 -and (Ask-YesNo "Fernseher $($ready[0]) ist schon verbunden. Den verwenden?" $true)) {
    $script:Serial = $ready[0]
  } else {
    Write-Host ''
    Write-Host 'Am Fernseher: Einstellungen > System > Entwickleroptionen > Kabelloses Debugging (einschalten).'
    if (-not (Ask-YesNo 'Wurde dieser PC schon einmal mit dem Fernseher gekoppelt?' $false)) {
      Write-Host 'Am Fernseher: "Gerät mit Kopplungscode koppeln" wählen und das Fenster offen lassen.'
      $pairAt = (Read-Host 'IP-Adresse:Port aus dem Kopplungsfenster (z. B. 192.168.178.40:37123)').Trim()
      $code = (Read-Host 'Sechsstelliger Kopplungscode').Trim()
      $pairOut = (& $script:Adb pair $pairAt $code 2>&1 | Out-String).Trim()
      Write-Host $pairOut
      if ($pairOut -notmatch 'Successfully paired') { throw 'Koppeln hat nicht geklappt. Code und Port prüfen (der Code gilt nur kurz) und neu starten.' }
    }
    $connectAt = (Read-Host 'IP-Adresse:Port, die unter "Kabelloses Debugging" steht (anderer Port als beim Koppeln)').Trim()
    $connOut = (& $script:Adb connect $connectAt 2>&1 | Out-String).Trim()
    Write-Host $connOut
    if ($connOut -notmatch 'connected to') { throw 'Verbinden hat nicht geklappt. Ist der PC im selben WLAN wie der Fernseher?' }
    $script:Serial = $connectAt
  }
  $model = Invoke-Adb shell getprop ro.product.model
  $android = Invoke-Adb shell getprop ro.build.version.release
  Write-Host "Verbunden: $model (Android $android)"
  return $model
}

function Get-PackageSet([string[]]$Flags = @()) {
  $set = @{}
  (Invoke-Adb shell pm list packages @Flags) -split "`r?`n" | ForEach-Object {
    if ($_ -match '^package:(.+)$') { $set[$Matches[1].Trim()] = $true }
  }
  return $set
}

# Turns off ads, tracking and bloat listed in pakete.txt (user 0, reversible).
function Invoke-Debloat([switch]$Probelauf) {
  $groups = [ordered]@{
    werbung   = @{ Frage = $null; Standard = $true }
    alexa     = @{ Frage = 'Amazon Alexa abschalten?'; Standard = $true }
    spiegeln  = @{ Frage = 'TCL-Bildschirmspiegelung (Miracast/T-Cast) abschalten? Chromecast bleibt.'; Standard = $true }
    ytmusic   = @{ Frage = 'YouTube Music abschalten?'; Standard = $false }
    assistant = @{ Frage = 'Google Assistant abschalten? Dann gehen Mikrofon-Taste und Sprachsuche nicht mehr.'; Standard = $false }
    tracking  = @{ Frage = 'TCL-Analysedienst (ttvs) abschalten? ACHTUNG: Dann kommen auch keine Firmware-Updates mehr.'; Standard = $false }
  }
  $list = Get-Content (Join-Path $script:Here 'pakete.txt') -Encoding UTF8 | Where-Object { $_ -and -not $_.StartsWith('#') } | ForEach-Object {
    $p = $_.Split('|'); [pscustomobject]@{ Gruppe = $p[0].Trim(); Paket = $p[1].Trim(); Info = $p[2].Trim() }
  }
  $chosen = @{}
  foreach ($g in $groups.Keys) {
    $cfg = $groups[$g]
    $chosen[$g] = if ($cfg.Frage) { Ask-YesNo $cfg.Frage $cfg.Standard } else { $true }
  }
  $installed = Get-PackageSet
  $enabled = Get-PackageSet @('-e')
  $plan = @($list | Where-Object { $chosen[$_.Gruppe] -and $installed[$_.Paket] -and $enabled[$_.Paket] })
  $already = @($list | Where-Object { $chosen[$_.Gruppe] -and $installed[$_.Paket] -and -not $enabled[$_.Paket] }).Count
  $missing = @($list | Where-Object { $chosen[$_.Gruppe] -and -not $installed[$_.Paket] }).Count
  Write-Host "Wird abgeschaltet ($($plan.Count)):"
  $plan | ForEach-Object { Write-Host ('  - ' + $_.Info) }
  Write-Host "Schon aus: $already, auf diesem TV nicht vorhanden: $missing"
  $anim = Ask-YesNo 'Animationen auf 0,5x stellen (Menüs fühlen sich schneller an)?' $true
  if ($Probelauf) { Write-Host 'Probelauf: nichts geändert.' -ForegroundColor Yellow; return }
  $done = 0; $failed = 0
  foreach ($item in $plan) {
    $out = Invoke-Adb shell pm disable-user --user 0 $item.Paket
    if ($out -match 'disabled-user') { Remember ('paket|' + $item.Paket); $done++; Write-Host ('  aus: ' + $item.Info) -ForegroundColor Green }
    else { $failed++; Write-Host ('  NICHT geklappt: ' + $item.Paket + ' -> ' + $out) -ForegroundColor Yellow }
  }
  if ($anim) {
    foreach ($key in 'window_animation_scale', 'transition_animation_scale', 'animator_duration_scale') {
      $old = Invoke-Adb shell settings get global $key
      if (-not $old -or $old -eq 'null') { $old = '1' }
      Remember ('einstellung|' + $key + '|' + $old)
      Invoke-Adb shell settings put global $key 0.5 | Out-Null
    }
    Write-Host '  Animationen: 0,5x' -ForegroundColor Green
  }
  Write-Host "Abgeschaltet: $done, Fehler: $failed"
}

$script:App = 'app.cleanframe.tv'
$script:Guard = 'app.cleanframe.tv/app.cleanframe.tv.HomeGuard'

# Presses Home on the TV and reports whether CleanFrame ends up in front.
function Test-HomeKey {
  Invoke-Adb shell input keyevent KEYCODE_HOME | Out-Null
  Start-Sleep -Seconds 4
  $top = Invoke-Adb shell "dumpsys activity activities | grep -m1 -E 'topResumedActivity|mResumedActivity'"
  Write-Host ('  Vorne nach Home-Taste: ' + $top)
  return ($top -match 'app\.cleanframe\.tv')
}

# Everything Claude needs to see in the log when the start screen does not behave.
function Show-HomeState {
  Step 'Zustand (für die Fehlersuche)'
  Write-Host ('CleanFrame: ' + (Invoke-Adb shell "dumpsys package $($script:App) | grep -m1 versionName"))
  Write-Host ('Google TV Home: ' + (Invoke-Adb shell "dumpsys package com.google.android.apps.tv.launcherx | grep -m1 versionName"))
  Write-Host ('Dienst eingetragen: ' + (Invoke-Adb shell settings get secure enabled_accessibility_services))
  Write-Host ('Bedienungshilfen an: ' + (Invoke-Adb shell settings get secure accessibility_enabled))
  Write-Host ('Laufzeit: ' + (Invoke-Adb shell cat /proc/uptime))
  Write-Host (Invoke-Adb shell "dumpsys accessibility | grep -i -E 'cleanframe|bound services|enabled services|crashed'")
  Write-Host 'HomeGuard-Meldungen:'
  Write-Host (Invoke-Adb shell "logcat -d -v time | grep -i -E 'HomeGuard|cleanframe' | tail -n 30")
}

# Turns the start-screen service on (again) and checks it with a real Home key press.
function Enable-HomeGuard {
  $services = Invoke-Adb shell settings get secure enabled_accessibility_services
  $enabledFlag = Invoke-Adb shell settings get secure accessibility_enabled
  if ($services -notmatch [regex]::Escape($script:Guard)) {
    Remember ('sicher|enabled_accessibility_services|' + $services)
    $new = if (-not $services -or $services -eq 'null') { $script:Guard } else { $services + ':' + $script:Guard }
    Invoke-Adb shell settings put secure enabled_accessibility_services $new | Out-Null
  }
  if ($enabledFlag -ne '1') {
    Remember ('sicher|accessibility_enabled|' + $enabledFlag)
    Invoke-Adb shell settings put secure accessibility_enabled 1 | Out-Null
  }
  Start-Sleep -Seconds 2
  if (Test-HomeKey) { Write-Host '  Selbsttest bestanden: Die Home-Taste öffnet CleanFrame.' -ForegroundColor Green; return $true }
  Write-Host '  Selbsttest: Die Home-Taste zeigt noch Google TV.' -ForegroundColor Yellow
  return $false
}
