# Fernseher einrichten (TCL 65C7K)

Ein Doppelklick erledigt drei Dinge: **CleanFrame installieren**, **Werbung und Ballast abschalten** und **CleanFrame als Startbildschirm** einrichten. Nichts wird gelöscht. `Rueckgaengig.bat` nimmt alles zurück.

## Anleitung (Windows-PC im selben WLAN wie der Fernseher)

1. **Am Fernseher:** Einstellungen → System → Info → 7× auf „Android TV-Betriebssystem-Build“ klicken, bis „Sie sind jetzt Entwickler“ erscheint (nur beim ersten Mal).
2. **Am Fernseher:** Einstellungen → System → Entwickleroptionen → **Kabelloses Debugging** einschalten.
3. **Am PC:** **`TV-einrichten.bat`** doppelklicken und alle Fragen mit **Enter** bestätigen. Ist der PC schon gekoppelt, findet das Skript den Fernseher von selbst. Sonst fragt es nach IP:Port und Code vom Fernseher („Gerät mit Kopplungscode koppeln“).
4. Fragt der Fernseher etwas (z. B. ob die App installiert werden darf): **Zulassen**.
5. Am Ende startet das Skript den Fernseher neu, wartet und **prüft selbst**, ob danach CleanFrame vorne ist (ca. 3 Minuten). Ist der Fernseher danach nicht erreichbar: Debugging wieder einschalten und **`Pruefen.bat`** starten.

Jeder Lauf legt ein Protokoll und Bildschirmfotos vom Fernseher in diesen Ordner. Wer erst nur schauen will, startet `Probelauf.bat`: Damit wird nichts geändert.

## CleanFrame bedienen

- **HDMI-Eingang umbenennen:** Zahnrad → TV → Inputs → Rename inputs
- **Apps auswählen und umsortieren:** Zahnrad → Apps on Home
- **Zum originalen Google TV:** Zurück-Taste auf Home → „Google TV Home“

## Was abgeschaltet wird

- **Immer:** TCL-Werbezeilen und -Empfehlungen, Werbenachrichten, TCL Channel/TV+, Tracking (Samba TV, Protokoll-Upload), Hintergrund-Installer für Partner-Apps, Demo- und Hotelmodus, Google-Feedback und Partner-Pings, Play Games.
- **Standard ja:** Alexa, TCL-Bildschirmspiegelung (Chromecast bleibt).
- **Standard nein:** YouTube Music; Google Assistant (Mikrofon-Taste); TCL-Analysedienst `ttvs` (damit kommen auch keine Firmware-Updates mehr).
- **Bleibt:** HDMI/Live-TV, Eingangsauswahl, Fernbedienung, Play Store, Chromecast, Game Bar und der Google-TV-Startbildschirm im Hintergrund.

**So funktioniert der Startbildschirm:** Ein kleiner Bedienungshilfe-Dienst („CleanFrame als Startbildschirm“) öffnet CleanFrame, sobald Google TV seinen eigenen Startbildschirm vorne zeigt: nach der Home-Taste, nach einem Neustart und nach dem Aufwachen. Er erkennt nur, welche App vorne ist, und liest keine Inhalte und keine Eingaben. Setzt der Fernseher den Dienst zurück, schaltet CleanFrame ihn selbst wieder ein. Abschalten geht unter Einstellungen → Bedienungshilfen oder mit `Rueckgaengig.bat`.

Paketliste: `pakete.txt`. Quellen sind getestete C7K-Listen von tvdebloat.com (UK, Brasilien) sowie techpp.app. Jeder Lauf schreibt ein Protokoll in diesen Ordner.
