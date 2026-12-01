# Fernseher einrichten (TCL 65C7K)

Ein Doppelklick erledigt drei Dinge: **CleanFrame installieren**, **Werbung und Ballast abschalten** und **CleanFrame als Startbildschirm** einrichten. Nichts wird gelöscht. `Rueckgaengig.bat` nimmt alles zurück.

## Anleitung (Windows-PC im selben Netz wie der Fernseher)

1. **Am Fernseher:** **LAN-Kabel einstecken** und das **WLAN eingeschaltet lassen**: Der PC spricht über WLAN mit dem Fernseher.
2. **Am Fernseher:** Einstellungen → System → Entwickleroptionen → **Kabelloses Debugging** einschalten.
3. **Am PC:** **`TV-einrichten.bat`** doppelklicken und alle Fragen mit **Enter** bestätigen.
4. Die Umstellung auf CleanFrame läuft direkt auf dem Fernseher: Google TV Home und die Google-TV-Einrichtung werden abgeschaltet, CleanFrame wird Startbildschirm, der Fernseher prüft das selbst und stellt bei einem Fehler sofort alles zurück.
5. Reißt danach die Verbindung zum PC ab (das WLAN gehörte zur Google-TV-Einrichtung), ist das eingeplant: Am Fernseher Home drücken – es erscheint CleanFrame. Dann einmal neu starten (Ein/Aus lange drücken → Neu starten).

Das LAN-Kabel bleibt danach dran. Willst du später doch WLAN: in den Einstellungen neu verbinden – das neue Profil gehört dann nicht mehr zur Einrichtung.

## CleanFrame bedienen

- **HDMI-Eingang umbenennen:** Zahnrad → TV → Inputs → Rename inputs
- **Apps auswählen und umsortieren:** Zahnrad → Apps on Home
- **Android-Einstellungen (Bild, Ton, Netzwerk):** Zahnrad → TV → TV settings

## Was abgeschaltet wird

- **Immer:** TCL-Werbezeilen und -Empfehlungen, Werbenachrichten, TCL Channel/TV+, Tracking (Samba TV, Protokoll-Upload), Hintergrund-Installer für Partner-Apps, Demo- und Hotelmodus, Google-Feedback und Partner-Pings, Play Games.
- **Standard ja:** Alexa, TCL-Bildschirmspiegelung (Chromecast bleibt).
- **Standard nein:** YouTube Music; Google Assistant (Mikrofon-Taste); TCL-Analysedienst `ttvs` (damit kommen auch keine Firmware-Updates mehr).
- **Bleibt:** HDMI/Live-TV, Eingangsauswahl, Fernbedienung, Play Store, Chromecast und Game Bar (für Konsolen).

**Einstellungen-Taste und Fernbedienungs-Helfer:** Auf dem CleanFrame-Startbildschirm öffnet die Einstellungen-Taste die CleanFrame-Einstellungen, in jeder anderen App und auf HDMI ein Panel rechts mit Bild, Ton, Eingängen und allen Einstellungen. Das und die angelernten Netflix-/Prime-/YouTube-Tasten erledigt der Fernbedienungs-Helfer (eine Bedienungshilfe von CleanFrame). Das Skript schaltet ihn bei jedem Lauf ein und erlaubt CleanFrame, ihn selbst wieder einzuschalten, wenn TCL ihn abschaltet.

**Eigene Icons:** Weiße PNG-Dateien mit transparentem Hintergrund im Ordner `Icons` (z. B. `playstation.png`, `switch.png`) kopiert das Skript bei jedem Lauf auf den Fernseher. In CleanFrame stehen sie dann ganz vorn in der Icon-Auswahl (OK lange auf einer HDMI-Kachel halten). Eingänge, die PlayStation oder Switch heißen, bekommen sie automatisch. Die Icons gehören nicht zur App und landen nicht auf GitHub.

**Gut zu wissen:** Der Google-TV-Startbildschirm ist abgeschaltet, nicht gelöscht. Die Netflix-/YouTube-Tasten der Fernbedienung können dadurch ausfallen; die Apps öffnest du dann über CleanFrame. „Google TV Home“ in CleanFrame meldet, dass er abgeschaltet ist. `Rueckgaengig.bat` stellt alles wieder her.

**Technik:** Google TV Home und die Google-TV-Einrichtung (sie hat einen eigenen Ersatz-Startbildschirm) werden abgeschaltet, nicht gelöscht, und CleanFrame als Startbildschirm des Systems eingetragen. Das erledigt ein kleines Skript direkt auf dem Fernseher, damit ein Abbruch der WLAN-Verbindung es nicht unterbrechen kann; es prüft Androids eigene Startbildschirm-Auswahl und stellt bei einem Fehler alles selbst zurück. `Rueckgaengig.bat` schaltet alles wieder ein (dafür muss der PC den Fernseher erreichen, also WLAN verbunden).

Paketliste: `pakete.txt`. Quellen sind getestete C7K-Listen von tvdebloat.com (UK, Brasilien) sowie techpp.app. Jeder Lauf schreibt ein Protokoll in diesen Ordner.
