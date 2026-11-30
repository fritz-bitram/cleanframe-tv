# Fernseher einrichten (TCL 65C7K)

Ein Doppelklick erledigt drei Dinge: **CleanFrame installieren**, **Werbung und Ballast abschalten** und **CleanFrame als Startbildschirm** einrichten. Nichts wird gelöscht. `Rueckgaengig.bat` nimmt alles zurück.

## Anleitung (Windows-PC im selben WLAN wie der Fernseher)

1. **Am Fernseher:** Einstellungen → System → Info → 7× auf „Android TV-Betriebssystem-Build“ klicken, bis „Sie sind jetzt Entwickler“ erscheint.
2. **Am Fernseher:** Einstellungen → System → Entwickleroptionen → **Kabelloses Debugging** einschalten, dann „Gerät mit Kopplungscode koppeln“ öffnen. Das Fenster offen lassen.
3. **Am PC:** Diesen Ordner entpacken und **`TV-einrichten.bat`** doppelklicken.
4. Das Skript fragt nach IP:Port und Code. Beides abschreiben, was der Fernseher anzeigt. Alle weiteren Fragen mit **Enter** bestätigen.
5. Fragt der Fernseher selbst etwas (z. B. ob die App installiert werden darf): **Zulassen**.
6. Nach dem Neustart die **Home-Taste** drücken. Jetzt erscheint CleanFrame.

Fehlt ADB auf dem PC, installiert das Skript es nach Rückfrage. Wer erst nur schauen will, startet `Probelauf.bat`: Damit wird nichts geändert.

## CleanFrame bedienen

- **HDMI-Eingang umbenennen:** Zahnrad → TV → Inputs → Rename inputs
- **Apps auswählen und umsortieren:** Zahnrad → Apps on Home
- **Zum originalen Google TV:** Zurück-Taste auf Home → „Google TV Home“

## Was abgeschaltet wird

- **Immer:** TCL-Werbezeilen und -Empfehlungen, Werbenachrichten, TCL Channel/TV+, Tracking (Samba TV, Protokoll-Upload), Hintergrund-Installer für Partner-Apps, Demo- und Hotelmodus, Google-Feedback und Partner-Pings, Play Games.
- **Standard ja:** Alexa, TCL-Bildschirmspiegelung (Chromecast bleibt).
- **Standard nein:** YouTube Music; Google Assistant (Mikrofon-Taste); TCL-Analysedienst `ttvs` (damit kommen auch keine Firmware-Updates mehr).
- **Bleibt:** HDMI/Live-TV, Eingangsauswahl, Fernbedienung, Play Store, Chromecast, Game Bar und der Google-TV-Startbildschirm im Hintergrund.

**So funktioniert der Startbildschirm:** Ein kleiner Bedienungshilfe-Dienst („CleanFrame als Startbildschirm“) öffnet CleanFrame, sobald Google TV seinen eigenen Startbildschirm zeigt. Er liest keine Inhalte. Abschalten geht unter Einstellungen → Bedienungshilfen oder mit `Rueckgaengig.bat`. Laut Nutzerberichten setzen manche TCL-Fernseher diese Einstellung gelegentlich zurück. Dann `TV-einrichten.bat` einfach noch einmal starten.

Paketliste: `pakete.txt`. Quellen sind getestete C7K-Listen von tvdebloat.com (UK, Brasilien) sowie techpp.app. Jeder Lauf schreibt ein Protokoll in diesen Ordner.
