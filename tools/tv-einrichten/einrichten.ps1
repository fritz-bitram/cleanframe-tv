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
    Copy-OwnerIcons
    Enable-RemoteHelper
    Step 'Prüfen: Ist CleanFrame der Startbildschirm?'
    if (Repair-CleanFrameHome) { Remove-OtherLaunchers; Repair-CleanFrameHome | Out-Null }
    $systemHome = Get-SystemHome
    Write-Host ('  System-Startbildschirm: ' + $systemHome)
    if ($systemHome -match '^app\.cleanframe\.tv/') {
      Invoke-Adb shell input keyevent KEYCODE_HOME | Out-Null
      Start-Sleep -Seconds 4
      $front = Get-Front
      Write-Host ('  Vorne nach Home-Taste: ' + $front)
      $ok = $front -match 'app\.cleanframe\.tv'
    } else {
      # Google TV Home is still the system Home: the start-screen service has to pull CleanFrame forward.
      $ok = Test-HomeKey
      if (-not $ok) { Write-Host '  Schalte den Startbildschirm-Dienst erneut ein ...'; $ok = Enable-HomeGuard }
    }
    Show-HomeState 'pruefen'
    if ($ok) { Write-Host ''; Write-Host 'Alles in Ordnung: Die Home-Taste öffnet CleanFrame.' -ForegroundColor Green }
    else { Write-Host ''; Write-Host 'Noch nicht gelöst. Sag Claude Bescheid, Protokoll und Bildschirmfoto liegen in diesem Ordner.' -ForegroundColor Yellow }
    return
  }
  if ($model -notmatch 'C7K|Smart TV Pro' -and -not (Ask-YesNo "Das ist für den TCL C7K gemacht, das Gerät meldet '$model'. Trotzdem weiter?" $false)) { return }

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
    Copy-OwnerIcons
    Enable-RemoteHelper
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
  } else {
    Write-Host ''
    Write-Host 'Damit nur noch CleanFrame erscheint (auch nach jedem Neustart), wird der Google-TV-Startbildschirm abgeschaltet (nicht gelöscht).'
    Write-Host 'Folgen: Google-TV-Startseite mit Empfehlungen und Werbung ist weg. Die Netflix-/YouTube-Tasten der Fernbedienung können danach ausfallen.'
    Write-Host 'Das Skript prüft alles selbst, auch nach einem Neustart. Klappt etwas nicht, stellt es Google TV sofort wieder her.'
    if (Ask-YesNo 'CleanFrame zum einzigen Startbildschirm machen?' $true) {
      Remove-OtherLaunchers
      $real = Set-CleanFrameHome
      if ($real -eq $true) {
        Show-HomeState 'vor-neustart'
        Write-Host ''
        Write-Host 'Jetzt der echte Test: Der Fernseher startet neu, das Skript prüft danach selbst, falls er erreichbar bleibt.'
        if (Ask-YesNo 'Fernseher jetzt neu starten?' $true) { Test-AfterRestart | Out-Null }
      } elseif ($null -eq $real) {
        Write-Host ''
        Write-Host 'FERTIG. Am Fernseher: Home drücken (CleanFrame erscheint), dann einmal neu starten (Ein/Aus lange drücken > Neu starten).' -ForegroundColor Green
        Write-Host 'Zum Nachprüfen später: WLAN am Fernseher neu verbinden, Kabelloses Debugging an, Pruefen.bat.'
      } elseif (Test-Connected) {
        # Fallback: the start-screen service pulls CleanFrame forward; TCL switches it off at each restart.
        Write-Host ''
        Write-Host 'Ausweichlösung bis zum nächsten Neustart: Startbildschirm-Dienst (TCL schaltet ihn beim Neustart ab).' -ForegroundColor Yellow
        Enable-HomeGuard | Out-Null
        Show-HomeState 'ausweich'
      }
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
