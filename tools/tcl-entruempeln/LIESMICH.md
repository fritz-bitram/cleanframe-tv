# TCL C7K entrümpeln

Schaltet Werbung, Tracking und vorinstallierten Ballast auf dem TCL 65C7K ab. Nichts wird gelöscht: Die Apps werden nur deaktiviert, und `Rueckgaengig.bat` nimmt alles wieder zurück.

## So geht's (Windows-PC im selben WLAN wie der Fernseher)

1. **Am Fernseher:** Einstellungen → System → Info → 7× auf „Android TV-Betriebssystem-Build“ klicken, bis „Sie sind jetzt Entwickler“ erscheint.
2. **Am Fernseher:** Einstellungen → System → Entwickleroptionen → **Kabelloses Debugging** einschalten.
3. **Am PC:** Diesen Ordner entpacken und **`Probelauf.bat`** doppelklicken. Der Probelauf koppelt den PC mit dem Fernseher (IP, Port und Code stehen am Fernseher unter „Gerät mit Kopplungscode koppeln“) und zeigt, was abgeschaltet würde. Dabei wird nichts geändert. Fehlt ADB, bietet das Skript die Installation an.
4. **Am PC:** **`Entruempeln.bat`** doppelklicken und die Fragen beantworten. Die Standardantwort reicht jeweils mit Enter.
5. Den Fernseher neu starten (das Skript fragt danach) und kurz testen: HDMI, Fernbedienung, deine Apps.

**Etwas fehlt?** `Rueckgaengig.bat` schaltet alles wieder ein.

## Was abgeschaltet wird

- **Immer:** TCL-Werbezeilen und -Empfehlungen, Werbenachrichten, TCL Channel/TV+, Tracking (Samba TV, Protokoll-Upload), Hintergrund-Installer für Partner-Apps, Demo- und Hotelmodus, Google-Feedback und Partner-Pings, Play Games.
- **Auf Nachfrage (Standard ja):** Alexa, TCL-Bildschirmspiegelung (Chromecast bleibt).
- **Auf Nachfrage (Standard nein):** YouTube Music; Google Assistant (Mikrofon-Taste geht dann nicht mehr); TCL-Analysedienst `ttvs` (damit kommen auch keine Firmware-Updates mehr).
- Animationen auf 0,5×: Menüs fühlen sich schneller an.

**Bleibt unangetastet:** Live-TV/HDMI, Eingangsauswahl, Fernbedienung, Play Store, Chromecast, Game Bar (für die Konsole) und der Google-TV-Startbildschirm. Dessen Werbekacheln verschwinden erst, wenn CleanFrame ihn ersetzt. Das ist ein eigener Schritt, wenn CleanFrame läuft.

Die vollständige Liste steht in `pakete.txt`. Quellen sind getestete Listen für den TCL 55C7K (UK) und den 65C7K (Brasilien) von tvdebloat.com sowie die Liste von techpp.app. Ein Protokoll jedes Laufs landet in diesem Ordner.
