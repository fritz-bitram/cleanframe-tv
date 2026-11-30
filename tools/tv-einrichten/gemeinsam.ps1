# Gemeinsame Funktionen für einrichten.ps1 und rueckgaengig.ps1 (Windows PowerShell 5.1+)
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
  # stderr lines become plain text (no red PowerShell error blocks for harmless adb notices).
  $out = & $script:Adb -s $script:Serial @args 2>&1 | ForEach-Object { if ($_ -is [System.Management.Automation.ErrorRecord]) { $_.Exception.Message } else { $_ } } | Out-String
  return $out.Trim()
}

# Finds an already paired TV on the network (wireless debugging announces itself) and connects.
function Connect-ByMdns {
  $found = & $script:Adb mdns services 2>$null | Select-String -Pattern '_adb-tls-connect\S*\s+(\d+\.\d+\.\d+\.\d+:\d+)' | ForEach-Object { $_.Matches[0].Groups[1].Value }
  foreach ($addr in @($found)) {
    $out = (& $script:Adb connect $addr 2>&1 | Out-String).Trim()
    if ($out -match 'connected to') { return $addr }
  }
  return $null
}

function Connect-Tv {
  $script:Adb = Find-Adb
  & $script:Adb start-server 2>&1 | Out-Null
  $ready = @(& $script:Adb devices | Select-String -Pattern '^(\S+)\s+device$' | ForEach-Object { $_.Matches[0].Groups[1].Value })
  if ($ready.Count -eq 0) { $auto = Connect-ByMdns; if ($auto) { $ready = @($auto) } }
  if ($ready.Count -eq 1) {
    $script:Serial = $ready[0]
    Write-Host "Fernseher automatisch gefunden ($($ready[0]))."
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
  $script:Model = $model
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

# The activity that is in front on the TV right now.
function Get-Front {
  return Invoke-Adb shell "dumpsys activity activities | grep -E 'topResumedActivity|mResumedActivity' | head -n 1"
}

# How often HomeGuard has opened CleanFrame so far (from CleanFrame's own log; ASCII pattern on purpose).
function Get-GuardOpens {
  $n = Invoke-Adb shell "grep -c 'CleanFrame ge' /sdcard/Android/data/$($script:App)/files/homeguard.log 2>/dev/null"
  if ($n -match '^\d+$') { return [int]$n } else { return 0 }
}

# Presses Home on the TV. Passes only if HomeGuard really stepped in AND CleanFrame is in front,
# so a Home key that does nothing cannot pass by accident.
function Test-HomeKey {
  $before = Get-GuardOpens
  Invoke-Adb shell input keyevent KEYCODE_HOME | Out-Null
  Start-Sleep -Seconds 4
  $top = Get-Front
  $after = Get-GuardOpens
  Write-Host ('  Vorne nach Home-Taste: ' + $top)
  Write-Host ('  Startbildschirm-Dienst hat eingegriffen: ' + $(if ($after -gt $before) { 'ja' } else { 'nein' }))
  return (($top -match 'app\.cleanframe\.tv') -and ($after -gt $before))
}

# Saves what the TV shows right now as a PNG in this folder (for Claude to look at).
function Save-Screenshot([string]$Name) {
  $file = Join-Path $script:Here ('bildschirm-' + $Name + '-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.png')
  Invoke-Adb shell screencap -p /sdcard/cleanframe-shot.png | Out-Null
  Invoke-Adb pull /sdcard/cleanframe-shot.png $file | Out-Null
  Invoke-Adb shell rm -f /sdcard/cleanframe-shot.png | Out-Null
  if (Test-Path $file) { Write-Host ('  Bildschirmfoto: ' + (Split-Path -Leaf $file)) }
}

# After a restart: wait until the TV is reachable again and has finished booting.
function Wait-TvBack {
  Write-Host 'Warte bis zu 4 Minuten, ob der Fernseher erreichbar bleibt (sonst einfach später Pruefen.bat) ...'
  Start-Sleep -Seconds 30
  $deadline = (Get-Date).AddMinutes(4)
  while ((Get-Date) -lt $deadline) {
    $serials = @(& $script:Adb devices 2>$null | Select-String -Pattern '^(\S+)\s+device$' | ForEach-Object { $_.Matches[0].Groups[1].Value })
    if (-not $serials.Count) { $auto = Connect-ByMdns; if ($auto) { $serials = @($auto) } }
    foreach ($s in $serials) {
      $script:Serial = $s
      if ((Invoke-Adb shell getprop ro.product.model) -eq $script:Model -and (Invoke-Adb shell getprop sys.boot_completed) -eq '1') { return $true }
    }
    Start-Sleep -Seconds 5
  }
  return $false
}

# Everything Claude needs to see in the log when the start screen does not behave.
function Show-HomeState([string]$Name = 'zustand') {
  Step 'Zustand (für die Fehlersuche)'
  Write-Host ('CleanFrame: ' + (Invoke-Adb shell "dumpsys package $($script:App) | grep versionName | head -n 1"))
  Write-Host ('Recht Einstellungen: ' + (Invoke-Adb shell "dumpsys package $($script:App) | grep WRITE_SECURE_SETTINGS | head -n 1"))
  Write-Host ('Dienst eingetragen: ' + (Invoke-Adb shell settings get secure enabled_accessibility_services))
  Write-Host ('Bedienungshilfen an: ' + (Invoke-Adb shell settings get secure accessibility_enabled))
  Write-Host ('Laufzeit (s): ' + (Invoke-Adb shell cat /proc/uptime))
  Write-Host ('Gebunden: ' + (Invoke-Adb shell "dumpsys accessibility | grep -i -E 'bound services|crashed services' | head -n 2"))
  Write-Host ('Vorne: ' + (Get-Front))
  Write-Host ('System-Startbildschirm: ' + (Get-SystemHome))
  Write-Host ('Google TV Home: ' + (Invoke-Adb shell "pm list packages -d | grep -c $($script:GoogleHome)" | ForEach-Object { if ($_ -eq '1') { 'abgeschaltet' } else { 'aktiv' } }))
  Write-Host 'CleanFrame-Protokoll (letzte Einträge):'
  Write-Host (Invoke-Adb shell "tail -n 40 /sdcard/Android/data/$($script:App)/files/homeguard.log 2>/dev/null")
  Save-Screenshot $Name
}

# Turns the start-screen service on (again) and checks it with a real Home key press.
function Enable-HomeGuard {
  # Lets CleanFrame switch its own service back on if the TV turns it off at a restart.
  $grant = Invoke-Adb shell pm grant $script:App android.permission.WRITE_SECURE_SETTINGS
  if ($grant) { Write-Host ('  Recht setzen: ' + $grant) -ForegroundColor Yellow } else { Remember ('recht|' + $script:App + '|android.permission.WRITE_SECURE_SETTINGS') }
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

# Restart and, if the TV comes back on the network, check what it shows. The TV usually turns
# wireless debugging off at a restart; then the check is done later with Pruefen.bat.
function Test-AfterRestart {
  Step 'Neustart'
  Invoke-Adb reboot | Out-Null
  Write-Host 'Der Fernseher startet neu. Danach sollte direkt CleanFrame erscheinen.'
  Write-Host 'Zum Nachprüfen: Kabelloses Debugging am Fernseher wieder einschalten (CleanFrame > Settings > TV > TV settings) und Pruefen.bat starten.'
  if (-not (Wait-TvBack)) { return $false }
  Write-Host 'Fernseher ist wieder erreichbar. Warte 60 Sekunden ...'
  Start-Sleep -Seconds 60
  $front = Get-Front
  Show-HomeState 'nach-neustart'
  if ($front -match 'app\.cleanframe\.tv') { Write-Host ''; Write-Host 'Neustart geprüft: CleanFrame ist vorne.' -ForegroundColor Green; return $true }
  Write-Host ''; Write-Host 'Nach dem Neustart ist CleanFrame NICHT vorne. Sag Claude Bescheid, Protokoll und Bildschirmfoto liegen in diesem Ordner.' -ForegroundColor Yellow
  return $false
}

$script:GoogleHome = 'com.google.android.apps.tv.launcherx'

# Which activity Android itself would open as Home (the same lookup it does at every restart).
function Get-SystemHome {
  $out = Invoke-Adb shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME
  $line = @($out -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^\S+/\S+$' }) | Select-Object -Last 1
  return [string]$line
}

# Puts Google TV's Home back exactly as before (used for automatic rollback).
function Undo-CleanFrameHome([string]$OldRole, [string[]]$Components) {
  Invoke-Adb shell pm enable $script:GoogleHome | Out-Null
  foreach ($c in $Components) { Invoke-Adb shell pm enable $c | Out-Null }
  if ($OldRole) { Invoke-Adb shell cmd role add-role-holder --user 0 android.app.role.HOME $OldRole | Out-Null }
}

# Makes CleanFrame the TV's real Home: Google TV's Home is disabled (not deleted). Checked twice;
# on any failure everything is put back automatically.
function Set-CleanFrameHome {
  Step 'CleanFrame als einziger Startbildschirm'
  $candidates = @((Invoke-Adb shell cmd package query-activities --components -a android.intent.action.MAIN -c android.intent.category.HOME) -split "`r?`n" |
    ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^\S+/\S+$' })
  Write-Host ('  Startbildschirme im System: ' + ($candidates -join ', '))
  $oldRole = ((Invoke-Adb shell cmd role get-role-holders --user 0 android.app.role.HOME) -split '[;\s]+' | Where-Object { $_ -and $_ -ne $script:App } | Select-Object -First 1)
  if ($oldRole) { Remember ('rolle|android.app.role.HOME|' + $oldRole) }

  Invoke-Adb shell cmd role add-role-holder --user 0 android.app.role.HOME $script:App | Out-Null
  Invoke-Adb shell cmd package set-home-activity --user 0 "$($script:App)/.MainActivity" | Out-Null
  # Google TV's setup app has a recovery Home that would otherwise take over once Google TV Home is off.
  # Only that Home entry is disabled, not the setup app itself (it also manages Wi-Fi).
  $disabled = @()
  foreach ($c in ($candidates | Where-Object { $_ -like 'com.google.android.tungsten.setupwraith/*' })) {
    $o = Invoke-Adb shell pm disable-user --user 0 $c
    if ($o -match 'disabled') { Remember ('komponente|' + $c); $disabled += $c; Write-Host ('  aus: ' + $c) }
    else { Write-Host ('  nicht möglich: ' + $c + ' -> ' + $o) -ForegroundColor Yellow }
  }
  $o = Invoke-Adb shell pm disable-user --user 0 $script:GoogleHome
  if ($o -notmatch 'disabled-user') {
    Write-Host ('  Google TV Home ließ sich nicht abschalten: ' + $o) -ForegroundColor Yellow
    Undo-CleanFrameHome $oldRole $disabled
    return $false
  }
  Remember ('paket|' + $script:GoogleHome)
  Write-Host '  Google TV Home ist abgeschaltet.'
  Start-Sleep -Seconds 2

  # Check 1: what Android would open at the next restart.
  $systemHome = Get-SystemHome
  Write-Host ('  System-Startbildschirm: ' + $systemHome)
  # Check 2: a real Home key press.
  Invoke-Adb shell input keyevent KEYCODE_HOME | Out-Null
  Start-Sleep -Seconds 4
  $front = Get-Front
  Write-Host ('  Vorne nach Home-Taste: ' + $front)
  if ($systemHome -match '^app\.cleanframe\.tv/' -and $front -match 'app\.cleanframe\.tv') {
    Write-Host '  Geprüft: CleanFrame ist jetzt der Startbildschirm, auch nach einem Neustart.' -ForegroundColor Green
    return $true
  }
  Write-Host '  Prüfung fehlgeschlagen. Stelle Google TV Home automatisch wieder her ...' -ForegroundColor Yellow
  Undo-CleanFrameHome $oldRole $disabled
  Invoke-Adb shell input keyevent KEYCODE_HOME | Out-Null
  return $false
}
