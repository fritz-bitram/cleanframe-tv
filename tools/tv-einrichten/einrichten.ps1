# Fernseher einrichten: CleanFrame installieren, entrümpeln, CleanFrame als Startbildschirm.
# Alles umkehrbar mit Rueckgaengig.bat.
param([switch]$Probelauf)
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'gemeinsam.ps1')

$ApkUrl = 'https://github.com/fritz-bitram/cleanframe-tv/releases/latest/download/CleanFrame.apk'
$App = 'app.cleanframe.tv'
$Guard = 'app.cleanframe.tv/app.cleanframe.tv.HomeGuard'

try {
  Start-Transcript -Path (Join-Path $script:Here ('protokoll-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')) | Out-Null
  Write-Host '=== Fernseher einrichten: CleanFrame + entrümpeln ===' -ForegroundColor Cyan
  if ($Probelauf) { Write-Host 'PROBELAUF: Es wird nichts geändert.' -ForegroundColor Yellow }
  $model = Connect-Tv
  if ($model -notmatch 'C7K' -and -not (Ask-YesNo "Das ist für den TCL C7K gemacht, das Gerät meldet '$model'. Trotzdem weiter?" $false)) { return }

  # 1/3 CleanFrame
  Step '1/3  CleanFrame installieren'
  $hadApp = (Get-PackageSet)[$App]
  $apk = Join-Path $script:Here 'CleanFrame.apk'
  if (Test-Path $apk) { Write-Host 'Nutze CleanFrame.apk aus diesem Ordner.' }
  elseif (-not $Probelauf) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $apk = Join-Path $env:TEMP 'CleanFrame.apk'
    Write-Host 'Lade die neueste Version von GitHub ...'
    Invoke-WebRequest -Uri $ApkUrl -OutFile $apk -UseBasicParsing
  }
  if ($Probelauf) { Write-Host ('Würde installieren: ' + $(if ($hadApp) { 'Update' } else { 'neu' })) }
  else {
    $out = Invoke-Adb install -r $apk
    if ($out -match 'INSTALL_FAILED_UPDATE_INCOMPATIBLE') {
      if (-not (Ask-YesNo 'Die neue Version ist anders signiert. Alte entfernen und neu installieren? (Deine CleanFrame-Einstellungen gehen dabei verloren.)' $true)) { throw 'Abgebrochen.' }
      Invoke-Adb uninstall $App | Out-Null
      $out = Invoke-Adb install $apk
    }
    if ($out -notmatch 'Success') { throw ('Installation fehlgeschlagen: ' + $out) }
    if (-not $hadApp) { Remember ('app|' + $App) }
    Write-Host '  CleanFrame ist installiert.' -ForegroundColor Green
  }

  # 2/3 Entrümpeln
  Step '2/3  Werbung und Ballast abschalten'
  Invoke-Debloat -Probelauf:$Probelauf

  # 3/3 Startbildschirm
  Step '3/3  CleanFrame als Startbildschirm'
  if ($Probelauf) { Write-Host 'Probelauf beendet.'; return }
  Invoke-Adb shell am start -n "$App/.MainActivity" | Out-Null
  Write-Host 'CleanFrame wurde auf dem Fernseher geöffnet.'
  if (-not (Ask-YesNo 'Siehst du CleanFrame (Foto, Uhr, App-Kacheln)?' $true)) {
    Write-Host 'Dann bleibt der Google-TV-Startbildschirm. Schick Claude bitte die Protokolldatei aus diesem Ordner.' -ForegroundColor Yellow
  } elseif (Ask-YesNo 'Soll die Home-Taste künftig CleanFrame öffnen?' $true) {
    $services = Invoke-Adb shell settings get secure enabled_accessibility_services
    $enabledFlag = Invoke-Adb shell settings get secure accessibility_enabled
    if ($services -notmatch [regex]::Escape($Guard)) {
      Remember ('sicher|enabled_accessibility_services|' + $services)
      Remember ('sicher|accessibility_enabled|' + $enabledFlag)
      $new = if (-not $services -or $services -eq 'null') { $Guard } else { $services + ':' + $Guard }
      Invoke-Adb shell settings put secure enabled_accessibility_services $new | Out-Null
      Invoke-Adb shell settings put secure accessibility_enabled 1 | Out-Null
    }
    Write-Host '  Erledigt. Drück jetzt am Fernseher die Home-Taste: Es sollte CleanFrame erscheinen.' -ForegroundColor Green
  }

  Step 'Fertig'
  Write-Host 'Rückgängig jederzeit mit Rueckgaengig.bat.'
  if (Ask-YesNo 'Fernseher jetzt neu starten (empfohlen)?' $true) { Invoke-Adb reboot | Out-Null }
} catch {
  Write-Host ('FEHLER: ' + $_.Exception.Message) -ForegroundColor Red
  Write-Host 'Schick Claude bitte die Protokolldatei aus diesem Ordner.'
} finally {
  try { Stop-Transcript | Out-Null } catch {}
  Read-Host 'Enter zum Schließen' | Out-Null
}
