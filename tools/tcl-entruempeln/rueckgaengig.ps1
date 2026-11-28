# Nimmt alles zurück, was entruempeln.ps1 geändert hat (alle Läufe).
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'gemeinsam.ps1')
try {
  Write-Host '=== TCL C7K: Änderungen zurücknehmen ===' -ForegroundColor Cyan
  $files = @(Get-ChildItem -Path $script:BackupDir -Filter 'aenderungen-*.txt' -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
  if (-not $files.Count) { Write-Host 'Keine gespeicherten Änderungen gefunden.'; return }
  $lines = $files | ForEach-Object { Get-Content $_.FullName -Encoding UTF8 }
  $packages = @($lines | Where-Object { $_ -like 'paket|*' } | ForEach-Object { $_.Split('|')[1] } | Select-Object -Unique)
  # The oldest saved value is the original one.
  $settings = [ordered]@{}
  $lines | Where-Object { $_ -like 'einstellung|*' } | ForEach-Object { $p = $_.Split('|'); $settings[$p[1]] = $p[2] }
  Write-Host "$($packages.Count) Apps werden wieder eingeschaltet, $($settings.Count) Einstellungen zurückgesetzt."
  Connect-Tv | Out-Null
  if (-not (Ask-YesNo 'Jetzt zurücknehmen?' $true)) { return }
  foreach ($p in $packages) {
    $out = Invoke-Adb shell pm enable $p
    if ($out -match 'enabled') { Write-Host ('  an: ' + $p) -ForegroundColor Green } else { Write-Host ('  ' + $p + ' -> ' + $out) -ForegroundColor Yellow }
  }
  foreach ($k in $settings.Keys) { Invoke-Adb shell settings put global $k $settings[$k] | Out-Null }
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  $files | ForEach-Object { Rename-Item $_.FullName ($_.Name -replace '^aenderungen-', ('zurueckgenommen-' + $stamp + '-')) }
  Write-Host 'Fertig.' -ForegroundColor Cyan
  if (Ask-YesNo 'Fernseher jetzt neu starten?' $true) { Invoke-Adb reboot | Out-Null }
} catch {
  Write-Host ('FEHLER: ' + $_.Exception.Message) -ForegroundColor Red
} finally {
  Read-Host 'Enter zum Schließen' | Out-Null
}
