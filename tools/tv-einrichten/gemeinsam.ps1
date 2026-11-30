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
  Write-Host ('Startbildschirm-Rolle: ' + (Invoke-Adb shell cmd role get-role-holders --user 0 android.app.role.HOME))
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
  Write-Host ''; Write-Host 'Nach dem Neustart ist CleanFrame NICHT vorne.' -ForegroundColor Yellow
  if ($script:HomeUndo) { Undo-CleanFrameHome; Invoke-Adb shell input keyevent KEYCODE_HOME | Out-Null }
  Write-Host 'Sag Claude Bescheid, Protokoll und Bildschirmfotos liegen in diesem Ordner.' -ForegroundColor Yellow
  return $false
}

$script:GoogleHome = 'com.google.android.apps.tv.launcherx'

# Which activity Android itself would open as Home (the same lookup it does at every restart).
function Get-SystemHome {
  $out = Invoke-Adb shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME
  $line = @($out -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^\S+/\S+$' }) | Select-Object -Last 1
  return [string]$line
}

$script:SetupApp = 'com.google.android.tungsten.setupwraith'
$script:HomeUndo = $null

# Puts Google TV's Home back exactly as before (used for automatic rollback).
function Undo-CleanFrameHome {
  $u = $script:HomeUndo
  if (-not $u) { return }
  foreach ($pkg in $u.Packages) { Invoke-Adb shell pm enable $pkg | Out-Null }
  if ($u.OldRole) { Invoke-Adb shell cmd role add-role-holder --user 0 android.app.role.HOME $u.OldRole | Out-Null }
  Write-Host '  Google TV Home ist wiederhergestellt.' -ForegroundColor Yellow
}

# Registers CleanFrame as Home. Must run AFTER the other Home apps are switched off: Android binds
# the choice to the set of Home apps that exists at that moment.
function Set-HomePreference {
  Invoke-Adb shell cmd role add-role-holder --user 0 android.app.role.HOME $script:App | Out-Null
  Invoke-Adb shell cmd package set-home-activity --user 0 "$($script:App)/.MainActivity" | Out-Null
  Start-Sleep -Seconds 1
  return Get-SystemHome
}

# The Google setup app also owns Wi-Fi profiles it created during TV setup. Switching it off is
# only safe when the TV's Wi-Fi profile was not created by it (or the TV is on a cable).
function Test-SetupAppSafe {
  $status = Invoke-Adb shell cmd wifi status
  if ($status -match 'Wifi is (disabled|not connected)') { Write-Host '  Fernseher nutzt kein WLAN (Kabel), Einrichtungs-App kann aus.'; return $true }
  if ($status -notmatch 'connected to') { Write-Host '  WLAN-Status nicht lesbar, Einrichtungs-App bleibt an.' -ForegroundColor Yellow; return $false }
  # WLAN profiles carry their creator as cname=...; if that field cannot be read at all, stay safe.
  $total = Invoke-Adb shell "dumpsys wifi | grep -c 'cname='"
  $owned = Invoke-Adb shell "dumpsys wifi | grep -c 'cname=$($script:SetupApp)'"
  if ($total -notmatch '^\d+$' -or [int]$total -eq 0 -or $owned -notmatch '^\d+$') {
    Write-Host '  WLAN-Besitzer nicht sicher lesbar, Einrichtungs-App bleibt an.' -ForegroundColor Yellow
    return $false
  }
  if ([int]$owned -gt 0) {
    Write-Host '  Dein WLAN-Profil stammt aus der Google-TV-Einrichtung. Damit das WLAN nicht verloren geht, bleibt sie vorerst an.' -ForegroundColor Yellow
    Write-Host '  Einmalig nötig: Fernseher > Einstellungen > Netzwerk & Internet > dein WLAN > "Entfernen", WLAN neu verbinden, dann TV-einrichten.bat erneut starten.' -ForegroundColor Yellow
    return $false
  }
  Write-Host '  WLAN-Profil gehört nicht zur Einrichtungs-App, sie kann aus.'
  return $true
}

# Makes CleanFrame the TV's real Home. Google TV's Home (and if needed the Google setup app with its
# recovery Home) is switched off, not deleted. Verified with Android's own Home lookup and a Home
# key press; on any failure everything is restored automatically.
function Set-CleanFrameHome {
  Step 'CleanFrame als einziger Startbildschirm'
  $candidates = @((Invoke-Adb shell cmd package query-activities --components -a android.intent.action.MAIN -c android.intent.category.HOME) -split "`r?`n" |
    ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^\S+/\S+$' })
  Write-Host ('  Startbildschirme im System: ' + ($candidates -join ', '))
  $oldRole = ((Invoke-Adb shell cmd role get-role-holders --user 0 android.app.role.HOME) -split '[;\s]+' | Where-Object { $_ -and $_ -ne $script:App } | Select-Object -First 1)
  if ($oldRole) { Remember ('rolle|android.app.role.HOME|' + $oldRole) }
  $script:HomeUndo = @{ OldRole = $oldRole; Packages = @() }

  # 1. Google TV Home off.
  $o = Invoke-Adb shell pm disable-user --user 0 $script:GoogleHome
  if ($o -notmatch 'disabled-user') { Write-Host ('  Google TV Home ließ sich nicht abschalten: ' + $o) -ForegroundColor Yellow; return $false }
  Remember ('paket|' + $script:GoogleHome); $script:HomeUndo.Packages += $script:GoogleHome
  Write-Host '  Google TV Home ist abgeschaltet.'

  # 2. CleanFrame as Home, registered after the change.
  $systemHome = Set-HomePreference
  Write-Host ('  System-Startbildschirm: ' + $systemHome)

  # 3. If Google's recovery Home still wins, switch the setup app off (its entry alone is protected).
  if ($systemHome -notmatch '^app\.cleanframe\.tv/' -and $systemHome -like "$($script:SetupApp)/*") {
    if (Test-SetupAppSafe) {
      $o = Invoke-Adb shell pm disable-user --user 0 $script:SetupApp
      if ($o -match 'disabled-user') {
        Remember ('paket|' + $script:SetupApp); $script:HomeUndo.Packages += $script:SetupApp
        Write-Host '  Google-TV-Einrichtung (mit ihrem Ersatz-Startbildschirm) ist abgeschaltet.'
        $systemHome = Set-HomePreference
        Write-Host ('  System-Startbildschirm: ' + $systemHome)
      } else { Write-Host ('  Einrichtungs-App ließ sich nicht abschalten: ' + $o) -ForegroundColor Yellow }
    }
  }

  # 4. Verify: Android's own Home lookup (used at every restart) and a real Home key press.
  Invoke-Adb shell input keyevent KEYCODE_HOME | Out-Null
  Start-Sleep -Seconds 4
  $front = Get-Front
  Write-Host ('  Vorne nach Home-Taste: ' + $front)
  if ($systemHome -match '^app\.cleanframe\.tv/' -and $front -match 'app\.cleanframe\.tv') {
    Write-Host '  Geprüft: CleanFrame ist der Startbildschirm des Systems.' -ForegroundColor Green
    return $true
  }
  Write-Host '  Prüfung fehlgeschlagen. Stelle Google TV Home automatisch wieder her ...' -ForegroundColor Yellow
  Undo-CleanFrameHome
  Invoke-Adb shell input keyevent KEYCODE_HOME | Out-Null
  return $false
}

# LAN mode: wireless debugging only works over Wi-Fi. While still on Wi-Fi, switch adb to the
# classic port 5555 (works on cable too, until the next restart), then move the TV to the cable.
function Switch-ToLan {
  Step 'Umstieg auf LAN-Kabel'
  Invoke-Adb tcpip 5555 | Out-Null
  Start-Sleep -Seconds 3
  Write-Host 'Jetzt am Fernseher:'
  Write-Host '  1. LAN-Kabel einstecken.'
  Write-Host '  2. Einstellungen > Netzwerk und Internet > WLAN AUSschalten.'
  Write-Host '  3. Dort die IP-Adresse der Kabelverbindung ablesen (z. B. 192.168.178.70).'
  while ($true) {
    $ip = (Read-Host 'IP-Adresse der Kabelverbindung').Trim()
    $out = (& $script:Adb connect ($ip + ':5555') 2>&1 | Out-String).Trim()
    Write-Host $out
    if ($out -match 'connected to') { $script:Serial = $ip + ':5555'; break }
    Write-Host 'Nicht erreichbar. IP prüfen (Kabel steckt, WLAN aus?) und erneut eingeben.' -ForegroundColor Yellow
  }
  $wifi = Invoke-Adb shell cmd wifi status
  if ($wifi -notmatch 'Wifi is (disabled|not connected)') { throw 'Das WLAN ist noch verbunden. Bitte am Fernseher ausschalten und TV-einrichten-LAN.bat erneut starten.' }
  Write-Host '  Verbunden über Kabel, WLAN ist aus.' -ForegroundColor Green
}
