# Website für tact (tact.my)

Statische Seiten ohne Build und ohne fremde Server, auf Englisch (oben, der Standard) und Deutsch (`de/`): `index.html`, `features.html`, `download.html` und `contact.html`, dazu `style.css` und `site.js`. `funktionen.html` und `impressum.html` leiten nur auf die neuen Namen weiter.

- **Marke:** „tact“ immer klein. Die Wortmarke (`.wm`) trägt den Punkt und den Strich aus dem App-Symbol: Der Punkt steht auf der Grundlinie, der Strich liegt darunter. Das App-Symbol selbst liegt als `media/icon.png` (512 px), `media/icon-180.png` (Touch-Icon) und `media/icon.svg` (Favicon) bei, verkleinert aus `Support/AppIcon.png`.
- **Farbwelten:** Weiß ist der Standard (`:root`). Dazu die dunklen Glut, Lagune, Lavendel, Violett und Nacht (`data-theme` am `<html>`), oben rechts. Zu sehen ist nur der gewählte Punkt, die anderen klappen daneben auf. Die Wahl bleibt im Browser gespeichert.

## Raster

Jeder Abschnitt ist ein Kapitel (`.kapitel`): oben eine Linie, links Titel und Text, rechts das Bild. Alle Bilder, die Gliederung in der Leiste und der Inhalt der Unterseiten stehen an derselben Kante (`--bild` in `style.css`). Es gibt nur drei Schriftgrößen: `--titel`, `--punkt` und `--text`.

Der Punkt aus dem Logo sitzt in der Leiste auf der Linie und wandert zu dem Kapitel, das man gerade sieht (`punkten` in `site.js`).

Beim Scrollen gleitet jedes Kapitel herein: die Linie zieht sich auf, Titel und Text kommen von links, das Bild von rechts („Hereingleiten“ in `style.css`, `auftritt` in `site.js`). Wer im System „Bewegung reduzieren“ gewählt hat, sieht alles sofort.

## Aufbau der Startseite

1. **Einstieg** (`.start`): kleines Logo, Satz und Download, rechts der Schreibtisch des Nutzers als Video. Bewusst nicht bildschirmfüllend.
2. **Vergleich** (`.vergleich`): Regler zwischen frischem macOS und tact, daneben der Unterschied als Liste.
3. **Hauptfunktionen** (`.funktionen`): Dock, Widgets, Menüleiste, Ambience. Links aufklappen, rechts läuft das Video; jeder Unterpunkt springt an seine Stelle. `#dock`, `#widgets`, `#menubar`, `#ambience` öffnen sie direkt.
4. **Studio**, dann der Download.

Keine Boxen: Haarlinien trennen. Keine 3D-Uhren, 3D-Icons, Tiere oder Skulpturen zeigen und nichts erklären, was jeder kennt (Apps ziehen, hell und dunkel).

## Ansehen

```bash
python3 website/tools/ansehen.py    # http://localhost:4173
```

Adressen sind kurz und ohne `.html`: `/`, `/download`, `/de`, `/de/download`. `vercel.json` leitet die langen dorthin um, `ansehen.py` macht es lokal genauso. Alle Links und Bilder beginnen deshalb mit `/`; ein Doppelklick auf die Datei reicht nicht.

## Seiten ändern

Die Seiten entstehen aus `tools/pages.py` (gemeinsamer Kopf, Leiste und Fuß, alle Texte):

```bash
python3 tools/pages.py
```

## Videos und Bilder

Alles in `media/` stammt aus den 5K-Aufnahmen vom 28. und 29.12.2026 (`build/captures/v4`, nicht im Git), außer `vorher.jpg`: Das ist Apples Bild eines frischen macOS (`tools/vorher.webp`). `Tools/aufnehmen.sh <szene,…>` nimmt auf dem unsichtbaren Bildschirm auf: dein eigenes Setup, aber mit erfundenen Songs, Terminen und Systemwerten, alle Uhren auf 9:41. Alles in einem Rutsch (gut vier Minuten): `ZIEL=$PWD/build/captures/v4 Tools/aufnehmen.sh start,owncards,ownvolume,ownlooks,ownambience,ownstudio,menubar`. Die Maus bewegt sich dabei, das eigene Tact wird beendet und danach wieder gestartet.

```bash
A=<ordner mit den aufnahmen>
python3 tools/regie.py $A /tmp/clips              # Kamera für jedes Bild ausrechnen
swiftc -O tools/film.swift -o /tmp/film
MBPS=9 /tmp/film /tmp/clips/start.json $A media/start
MBPS=5 /tmp/film /tmp/clips/dock.json $A media/f-dock          # ebenso menubar; widgets und ambience mit 6
/tmp/film /tmp/clips/dock.json $A /tmp/probe --probe 1,4.5     # nur Standbilder ansehen
swiftc -O tools/bilder.swift -o /tmp/bilder && /tmp/bilder tools/vorher.webp $A media
```

- `regie.py`: welche Aufnahme, welcher Moment, welche Kamera. Schreibt auch `kapitel.json`; daraus macht `pages.py` die Unterpunkte.
- `kamera.py`: Die Kamera fährt wie an einer Feder, nie linear.
- `film.swift`: belichtet jedes Bild mit offenem Verschluss und schreibt HEVC, H.264 und das Standbild. Reste mit `.sb-` im Namen gehören weg.
- **Menüleiste:** macOS 27 zeichnet die ganze Leiste als ein Fenster, also sind in `menubar.mov` auch die Symbole anderer Apps. `regie.py` legt rechts von tact einen Flicken darüber (`flicken`), aus `leiste-leer.mov`: derselbe Hintergrund, aufgenommen ohne Leiste, aber mit der Schattierung darunter. Der Termin liegt zwischen den fremden Symbolen; `inhalt` rückt ihn an tact heran.
- **Schattierung:** Bei hellem Hintergrund legt macOS 27 unter die Leiste einen dunklen Verlauf (Fenster `underbelly`), auch über die Widgets. `tact-capture` lässt ihn weg, außer in `menubar`.

## Noch offen

- Ein Impressum mit Name und Anschrift fehlt (`impressum.html` leitet derzeit nur auf Kontakt weiter).
