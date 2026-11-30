# CleanFrame für Google TV (TCL 65C7K)

CleanFrame ersetzt den Google-TV-Startbildschirm durch ein ruhiges Home: Foto, Uhr, wenige Apps und deine HDMI-Eingänge mit eigenen Namen. Es gibt keine Werbung und keine Empfehlungen.

## Kurzanleitung

**Einmalig am PC oder Handy (ca. 5 Minuten)**

1. Auf [github.com](https://github.com) anmelden (oder kostenlos registrieren).
2. Neues Repository anlegen: Name `cleanframe-tv`, **Public**, leer lassen (kein README).
3. In Claude unter Einstellungen → Connectors GitHub verbinden und Zugriff auf `cleanframe-tv` erlauben.
4. Claude Bescheid geben. Claude lädt den Code hoch, baut die App in der Cloud und schickt dir den Download-Link.

**Am Fernseher (ca. 5 Minuten)**

5. Play Store öffnen und die App **Downloader** (von AFTVnews) installieren.
6. Downloader öffnen und den Link von Claude eintippen. Er hat die Form `github.com/<dein-name>/cleanframe-tv/releases/latest/download/CleanFrame.apk`.
7. Wenn der TV fragt: „Unbekannte Apps installieren“ für Downloader erlauben, dann **Installieren**.
8. CleanFrame öffnen. Home zeigt automatisch deine installierten Apps und die angeschlossenen HDMI-Eingänge.

**Einrichten mit der Fernbedienung**

- Eingänge umbenennen: Zahnrad → TV → Inputs → Rename inputs.
- Apps hinzufügen, entfernen oder umsortieren: Zahnrad → Apps on Home (höchstens 9).
- Hintergrund und Stil ändern: Zahnrad → Appearance.

## Updates

Claude ändert den Code, und GitHub baut automatisch eine neue Version. Am TV lädst du sie über denselben Link in Downloader erneut herunter und installierst sie.

## Noch nicht automatisch

- **Home-Taste und Entrümpeln:** `tools/tv-einrichten/TV-einrichten.bat` installiert die APK per ADB, schaltet Werbung und Ballast ab und aktiviert den optionalen Bedienungshilfe-Dienst `HomeGuard`. Der Dienst öffnet CleanFrame, sobald Google TVs eigener Startbildschirm erscheint; im System wird dafür nichts deaktiviert.

## Technik (für Entwickler)

- `android/` verpackt das unveränderte `../app` in einen WebView. `TvBridge.kt` stellt `window.CleanFrameAndroid` bereit, `app/device.js` → `androidDevice()` nutzt es. Der Samsung-/Tizen-Pfad bleibt unverändert.
- Gebaut wird die APK von `.github/workflows/android-apk.yml`. Lokal geht es mit Android Studio: diesen Ordner öffnen, dann Build → Build APK(s).
- Für eine gleichbleibende Signatur, damit Updates die Einstellungen behalten: die Secrets `CLEANFRAME_KEYSTORE_B64` und `CLEANFRAME_KEYSTORE_PASSWORD` setzen (Alias `cleanframe`). Ohne sie signiert der Build mit einem einmaligen Debug-Schlüssel.
- Im Browser prüfen: `npm run check:android` testet gegen eine simulierte Brücke. Ob das Umschalten auf HDMI über `TvContract.buildChannelUriForPassthroughInput` auf der TCL-Firmware funktioniert, zeigt erst der Test am Gerät.
