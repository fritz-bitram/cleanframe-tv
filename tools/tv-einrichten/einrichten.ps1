# Fernseher einrichten: CleanFrame installieren, entrümpeln, CleanFrame als Startbildschirm.
# Alles umkehrbar mit Rueckgaengig.bat.
param([switch]$Probelauf, [switch]$NurPruefen)
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'gemeinsam.ps1')

$ApkUrl = 'https://github.com/fritz-bitram/cleanframe-tv/releases/latest/download/CleanFrame.apk'

try {
  Start-Transcript -Path (Join-Path $script:Here ('protokoll-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')) | Out-Null
  Write-Host '=== Fernseher einrichten: CleanFrame + entrümpeln ===' -ForegroundColor Cyan
  if ($Probelauf) { Write-Host 'PROBELAUF: Es wird nichts geändert.' -ForegroundColor Yellow }
  $model = Connect-Tv
  if ($NurPruefen) {
    Step 'Prüfen: Öffnet die Home-Taste CleanFrame?'
    $ok = Test-HomeKey
    if (-not $ok) { Write-Host '  Schalte den Startbildschirm-Dienst erneut ein ...'; $ok = Enable-HomeGuard }
    Show-HomeState 'pruefen'
    if ($ok) { Write-Host ''; Write-Host 'Alles in Ordnung.' -ForegroundColor Green }
    else { Write-Host ''; Write-Host 'Noch nicht gelöst. Sag Claude Bescheid, das Protokoll liegt in diesem Ordner.' -ForegroundColor Yellow }
    return
  }
  if ($model -notmatch 'C7K' -and -not (Ask-YesNo "Das ist für den TCL C7K gemacht, das Gerät meldet '$model'. Trotzdem weiter?" $false)) { return }

  # 1/3 CleanFrame
  Step '1/3  CleanFrame installieren'
  $hadApp = (Get-PackageSet)[$script:App]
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
      Invoke-Adb uninstall $script:App | Out-Null
      $out = Invoke-Adb install $apk
    }
    if ($out -notmatch 'Success') { throw ('Installation fehlgeschlagen: ' + $out) }
    if (-not $hadApp) { Remember ('app|' + $script:App) }
    Write-Host '  CleanFrame ist installiert.' -ForegroundColor Green
  }

  # 2/3 Entrümpeln
  Step '2/3  Werbung und Ballast abschalten'
  Invoke-Debloat -Probelauf:$Probelauf

  # 3/3 Startbildschirm
  Step '3/3  CleanFrame als Startbildschirm'
  if ($Probelauf) { Write-Host 'Probelauf beendet.'; return }
  Invoke-Adb shell am start -n "$($script:App)/.MainActivity" | Out-Null
  Write-Host 'CleanFrame wurde auf dem Fernseher geöffnet.'
  Start-Sleep -Seconds 4
  Save-Screenshot 'cleanframe'
  if (-not (Ask-YesNo 'Siehst du CleanFrame (Foto, Uhr, App-Kacheln)?' $true)) {
    Write-Host 'Dann bleibt der Google-TV-Startbildschirm.' -ForegroundColor Yellow
  } elseif (Ask-YesNo 'Soll die Home-Taste künftig CleanFrame öffnen?' $true) {
    $guard = Enable-HomeGuard
    Show-HomeState 'vor-neustart'
    if ($guard -and (Ask-YesNo 'Jetzt den Neustart-Test machen? (Fernseher startet neu, das Skript prüft danach selbst; ca. 3 Minuten)' $true)) {
      Test-AfterRestart | Out-Null
    }
  }

  Step 'Fertig'
  Write-Host 'Rückgängig jederzeit mit Rueckgaengig.bat. Später prüfen: Pruefen.bat.'
} catch {
  Write-Host ('FEHLER: ' + $_.Exception.Message) -ForegroundColor Red
  Write-Host 'Schick Claude bitte die Protokolldatei aus diesem Ordner.'
} finally {
  try { Stop-Transcript | Out-Null } catch {}
  Read-Host 'Enter zum Schließen' | Out-Null
}
