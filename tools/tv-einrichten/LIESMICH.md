# Fernseher einrichten (TCL 65C7K)

Ein Doppelklick erledigt drei Dinge: **CleanFrame installieren**, **Werbung und Ballast abschalten** und **CleanFrame als Startbildschirm** einrichten. Nichts wird gelöscht. `Rueckgaengig.bat` nimmt alles zurück.

## Anleitung (Windows-PC im selben WLAN wie der Fernseher)

1. **Am Fernseher:** Einstellungen → System → Entwickleroptionen → **Kabelloses Debugging** einschalten. Beim allerersten Mal vorher unter System → Info 7× auf „Android TV-Betriebssystem-Build“ klicken.
2. **Am PC:** **`TV-einrichten.bat`** doppelklicken und alle Fragen mit **Enter** bestätigen.
3. Fragt der Fernseher etwas (z. B. ob die App installiert werden darf): **Zulassen**.
4. Das Skript schaltet den Google-TV-Startbildschirm ab und **prüft sofort selbst**, ob CleanFrame der Startbildschirm ist, auch für den nächsten Neustart. Klappt das nicht, stellt es Google TV automatisch wieder her.
5. Danach startet der Fernseher neu. Es erscheint CleanFrame.

**Nachprüfen (optional):** Kabelloses Debugging wieder einschalten (CleanFrame → Settings → TV → TV settings → System → Entwickleroptionen) und **`Pruefen.bat`** starten. Ein Protokoll und Bildschirmfotos landen in diesem Ordner.

## CleanFrame bedienen

- **HDMI-Eingang umbenennen:** Zahnrad → TV → Inputs → Rename inputs
- **Apps auswählen und umsortieren:** Zahnrad → Apps on Home
- **Android-Einstellungen (Bild, Ton, Netzwerk):** Zahnrad → TV → TV settings

## Was abgeschaltet wird

- **Immer:** TCL-Werbezeilen und -Empfehlungen, Werbenachrichten, TCL Channel/TV+, Tracking (Samba TV, Protokoll-Upload), Hintergrund-Installer für Partner-Apps, Demo- und Hotelmodus, Google-Feedback und Partner-Pings, Play Games.
- **Standard ja:** Alexa, TCL-Bildschirmspiegelung (Chromecast bleibt).
- **Standard nein:** YouTube Music; Google Assistant (Mikrofon-Taste); TCL-Analysedienst `ttvs` (damit kommen auch keine Firmware-Updates mehr).
- **Bleibt:** HDMI/Live-TV, Eingangsauswahl, Fernbedienung, Play Store, Chromecast und Game Bar (für Konsolen).

**Gut zu wissen:** Der Google-TV-Startbildschirm ist abgeschaltet, nicht gelöscht. Die Netflix-/YouTube-Tasten der Fernbedienung können dadurch ausfallen; die Apps öffnest du dann über CleanFrame. „Google TV Home“ in CleanFrame meldet, dass er abgeschaltet ist. `Rueckgaengig.bat` stellt alles wieder her.

**Technik:** Google TV Home wird abgeschaltet und CleanFrame als Startbildschirm des Systems eingetragen. Springt danach Googles Ersatz-Startbildschirm der Einrichtungs-App ein, wird auch diese abgeschaltet – aber nur, wenn dein WLAN-Profil nicht zu ihr gehört (sonst sagt das Skript, wie du das WLAN einmal neu verbindest). Nach dem Neustart prüft das Skript selbst und stellt Google TV bei einem Fehlschlag automatisch wieder her. Ein Bedienungshilfe-Dienst dient nur noch als Ausweichlösung, weil TCL ihn bei jedem Neustart abschaltet.

Paketliste: `pakete.txt`. Quellen sind getestete C7K-Listen von tvdebloat.com (UK, Brasilien) sowie techpp.app. Jeder Lauf schreibt ein Protokoll in diesen Ordner.
