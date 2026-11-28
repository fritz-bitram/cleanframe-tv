# Gemeinsame Funktionen für entruempeln.ps1 und rueckgaengig.ps1 (Windows PowerShell 5.1+)
# 'Continue': adb writes harmless status lines to stderr, which 'Stop' would turn into aborts.
$ErrorActionPreference = 'Continue'
$script:Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:BackupDir = Join-Path $script:Here 'rueckgaengig-daten'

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
