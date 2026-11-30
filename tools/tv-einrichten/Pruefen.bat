@echo off
if not exist "%~dp0einrichten.ps1" (
  echo Bitte zuerst die ZIP-Datei entpacken: Rechtsklick ^> "Alle extrahieren", dann die Datei im entpackten Ordner starten.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0einrichten.ps1" -NurPruefen
if errorlevel 1 pause
