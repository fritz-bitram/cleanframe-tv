# TCL C7K entrümpeln: deaktiviert Werbung, Tracking und Bloatware für Benutzer 0.
# Nichts wird gelöscht. Jede Änderung wird protokolliert und lässt sich mit Rueckgaengig.bat zurücknehmen.
param([switch]$Probelauf)
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'gemeinsam.ps1')

$groups = [ordered]@{
  werbung   = @{ Frage = $null; Standard = $true }
  alexa     = @{ Frage = 'Amazon Alexa entfernen?'; Standard = $true }
  spiegeln  = @{ Frage = 'TCL-Bildschirmspiegelung (Miracast/T-Cast) entfernen? Chromecast bleibt.'; Standard = $true }
  ytmusic   = @{ Frage = 'YouTube Music entfernen?'; Standard = $false }
  assistant = @{ Frage = 'Google Assistant entfernen? Dann gehen Mikrofon-Taste und Sprachsuche nicht mehr.'; Standard = $false }
  tracking  = @{ Frage = 'TCL-Analysedienst (ttvs) entfernen? ACHTUNG: Damit kommen auch keine Firmware-Updates mehr.'; Standard = $false }
}

try {
  Start-Transcript -Path (Join-Path $script:Here ('protokoll-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')) | Out-Null
  Write-Host '=== TCL C7K entrümpeln ===' -ForegroundColor Cyan
  if ($Probelauf) { Write-Host 'PROBELAUF: Es wird nichts geändert.' -ForegroundColor Yellow }
  $model = Connect-Tv
  if ($model -notmatch 'C7K' -and -not (Ask-YesNo "Die Liste ist für den TCL C7K gemacht, das Gerät meldet '$model'. Trotzdem weiter?" $false)) { return }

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

  Write-Host ''
  Write-Host "Wird deaktiviert ($($plan.Count)):" -ForegroundColor Cyan
  $plan | ForEach-Object { Write-Host ('  - ' + $_.Info + '  [' + $_.Paket + ']') }
  Write-Host "Schon aus: $already, auf diesem TV nicht vorhanden: $missing"
  $anim = Ask-YesNo 'Animationen auf 0,5x stellen (Menüs fühlen sich schneller an)?' $true
  if ($Probelauf) { Write-Host 'Probelauf beendet.'; return }
  if (-not ($plan.Count -or $anim)) { Write-Host 'Nichts zu tun.'; return }
  if (-not (Ask-YesNo 'Jetzt ausführen?' $true)) { return }

  New-Item -ItemType Directory -Force -Path $script:BackupDir | Out-Null
  $backup = Join-Path $script:BackupDir ('aenderungen-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
  $done = 0; $failed = @()
  foreach ($item in $plan) {
    $out = Invoke-Adb shell pm disable-user --user 0 $item.Paket
    if ($out -match 'disabled-user') {
      Add-Content -Path $backup -Value ('paket|' + $item.Paket) -Encoding UTF8
      $done++; Write-Host ('  aus: ' + $item.Info) -ForegroundColor Green
    } else { $failed += $item.Paket; Write-Host ('  NICHT geklappt: ' + $item.Paket + ' -> ' + $out) -ForegroundColor Yellow }
  }
  if ($anim) {
    foreach ($key in 'window_animation_scale', 'transition_animation_scale', 'animator_duration_scale') {
      $old = Invoke-Adb shell settings get global $key
      if (-not $old -or $old -eq 'null') { $old = '1' }
      Add-Content -Path $backup -Value ('einstellung|' + $key + '|' + $old) -Encoding UTF8
      Invoke-Adb shell settings put global $key 0.5 | Out-Null
    }
    Write-Host '  Animationen: 0,5x' -ForegroundColor Green
  }
  Write-Host ''
  Write-Host "Fertig: $done deaktiviert, $($failed.Count) Fehler. Rückgängig jederzeit mit Rueckgaengig.bat." -ForegroundColor Cyan
  if (Ask-YesNo 'Fernseher jetzt neu starten (empfohlen)?' $true) { Invoke-Adb reboot | Out-Null }
} catch {
  Write-Host ('FEHLER: ' + $_.Exception.Message) -ForegroundColor Red
} finally {
  try { Stop-Transcript | Out-Null } catch {}
  Read-Host 'Enter zum Schließen' | Out-Null
}
