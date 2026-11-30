# Nimmt alles zurück, was einrichten.ps1 geändert hat (alle Läufe).
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'gemeinsam.ps1')
try {
  Write-Host '=== Fernseher: Änderungen zurücknehmen ===' -ForegroundColor Cyan
  $files = @(Get-ChildItem -Path $script:BackupDir -Filter 'aenderungen-*.txt' -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
  if (-not $files.Count) { Write-Host 'Keine gespeicherten Änderungen gefunden.'; return }
  $lines = $files | ForEach-Object { Get-Content $_.FullName -Encoding UTF8 }
  $packages = @($lines | Where-Object { $_ -like 'paket|*' } | ForEach-Object { $_.Split('|')[1] } | Select-Object -Unique)
  $apps = @($lines | Where-Object { $_ -like 'app|*' } | ForEach-Object { $_.Split('|')[1] } | Select-Object -Unique)
  # Newest file first, so the last value written per key is the original one.
  $global = [ordered]@{}; $secure = [ordered]@{}
  foreach ($l in $lines) {
    $p = $l.Split('|', 3)
    if ($p[0] -eq 'einstellung') { $global[$p[1]] = $p[2] }
    if ($p[0] -eq 'sicher') { $secure[$p[1]] = $p[2] }
  }
  Write-Host "$($packages.Count) Apps werden wieder eingeschaltet, $($global.Count + $secure.Count) Einstellungen zurückgesetzt."
  Connect-Tv | Out-Null
  if (-not (Ask-YesNo 'Jetzt zurücknehmen?' $true)) { return }
  foreach ($p in $packages) {
    $out = Invoke-Adb shell pm enable $p
    if ($out -match 'enabled') { Write-Host ('  an: ' + $p) -ForegroundColor Green } else { Write-Host ('  ' + $p + ' -> ' + $out) -ForegroundColor Yellow }
  }
  foreach ($c in @($lines | Where-Object { $_ -like 'komponente|*' } | ForEach-Object { $_.Split('|')[1] } | Select-Object -Unique)) {
    Write-Host ('  an: ' + $c + ' ' + (Invoke-Adb shell pm enable $c))
  }
  # Oldest saved Home role holder (normally Google TV Home) becomes Home again.
  $roles = @($lines | Where-Object { $_ -like 'rolle|*' } | ForEach-Object { $_.Split('|')[2] })
  if ($roles.Count) {
    Invoke-Adb shell cmd role add-role-holder --user 0 android.app.role.HOME $roles[-1] | Out-Null
    Write-Host ('  Startbildschirm wieder: ' + $roles[-1]) -ForegroundColor Green
  }
  foreach ($l in ($lines | Where-Object { $_ -like 'recht|*' } | Select-Object -Unique)) {
    $p = $l.Split('|'); Invoke-Adb shell pm revoke $p[1] $p[2] | Out-Null
  }
  foreach ($k in $global.Keys) { Invoke-Adb shell settings put global $k $global[$k] | Out-Null }
  foreach ($k in $secure.Keys) {
    $v = $secure[$k]
    if (-not $v -or $v -eq 'null') { Invoke-Adb shell settings delete secure $k | Out-Null }
    else { Invoke-Adb shell settings put secure $k $v | Out-Null }
  }
  if ($secure.Count) { Write-Host '  Home-Taste öffnet wieder Google TV.' -ForegroundColor Green }
  foreach ($a in $apps) {
    if (Ask-YesNo "CleanFrame ($a) auch deinstallieren?" $false) { Write-Host ('  ' + (Invoke-Adb uninstall $a)) }
  }
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  $files | ForEach-Object { Rename-Item $_.FullName ($_.Name -replace '^aenderungen-', ('zurueckgenommen-' + $stamp + '-')) }
  Write-Host 'Fertig.' -ForegroundColor Cyan
  if (Ask-YesNo 'Fernseher jetzt neu starten?' $true) { Invoke-Adb reboot | Out-Null }
} catch {
  Write-Host ('FEHLER: ' + $_.Exception.Message) -ForegroundColor Red
} finally {
  Read-Host 'Enter zum Schließen' | Out-Null
}
