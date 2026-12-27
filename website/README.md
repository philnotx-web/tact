# Website für tact (tact.my)

Statische Seiten ohne Build und ohne fremde Server, auf Englisch (oben, der Standard) und Deutsch (`de/`): `index.html`, `features.html`, `download.html` und `contact.html`, dazu `style.css` und `site.js`. `funktionen.html` und `impressum.html` leiten nur auf die neuen Namen weiter.

- **Marke:** „tact“ immer klein. Die Wortmarke (`.wm`) trägt den Punkt und den Strich aus dem App-Symbol: Der Punkt steht auf der Grundlinie, der Strich liegt darunter. Das App-Symbol selbst liegt als `media/icon.png` (512 px), `media/icon-180.png` (Touch-Icon) und `media/icon.svg` (Favicon) bei, verkleinert aus `Support/AppIcon.png`.
- **Farbwelten:** Weiß ist der Standard (hell wie das App-Symbol, steht in `:root`). Dazu die dunklen Glut, Lagune, Lavendel, Violett und Nacht (`data-theme` am `<html>`), als Punkte oben rechts und unten im Fuß. Die Wahl bleibt im Browser gespeichert.

## Ansehen

```bash
cd website && python3 -m http.server 4173
```

Pythons einfacher Server nimmt nur wenige gleichzeitige Verbindungen an; lädt die Seite viele Bilder auf einmal, brechen einzelne mit „connection reset“ ab. Das liegt am Server, nicht an der Seite.

## Seiten ändern

Die Seiten entstehen aus `tools/pages.py` (gemeinsamer Kopf, Leiste und Fuß, alle Texte):

```bash
python3 tools/pages.py
```

## Videos und Bilder

Alles in `media/` stammt aus den 5K-Aufnahmen vom 27.12.2026 (`build/captures/v3` auf dem Branch `claude/website-aufnahmen`). Dort nimmt `Tools/aufnehmen.sh <szene,…>` sie auf dem unsichtbaren Bildschirm auf: eigene Hintergründe, erfundene Songs, feste Werte, nichts Privates. Die Maus bewegt sich dabei, das eigene Tact wird beendet und danach wieder gestartet.

```bash
A=<ordner mit den aufnahmen>
python3 tools/regie.py $A /tmp/clips              # Kamera für jedes Bild ausrechnen
swiftc -O tools/film.swift -o /tmp/film
MBPS=6 POSTER=1 /tmp/film /tmp/clips/hero.json $A media/hero
/tmp/film /tmp/clips/hero.json $A /tmp/probe --probe 1,4.5      # nur Standbilder ansehen
swiftc -O tools/bilder.swift -o /tmp/bilder && /tmp/bilder $A media     # Looks, Studio, Kacheln
```

- `regie.py`: welche Aufnahme, welcher Moment, welche Kamera, welcher Übergang. Schreibt auch `kapitel.json`; daraus macht `pages.py` die Knöpfe unter den Videos.
- `kamera.py`: Die Kamera folgt dem Zeiger wie an einer Feder, nie linear.
- `film.swift`: belichtet jedes Bild mit offenem Verschluss (Bewegungsunschärfe) und schreibt HEVC in 1440p, H.264 in 1080p und das Standbild. Kacheln (`k-…`) gibt es nur in einer Größe. Neben den Dateien können Reste mit `.sb-` im Namen liegen bleiben; die gehören weg.
- Kommt `media/ambience.mp4` dazu (Clip `ambience` in `regie.py`), baut `pages.py` den Abschnitt dafür von selbst ein.

## Gegen Flimmern

- Der Hintergrund besteht aus radialen Verläufen, nicht aus `filter: blur()`; sonst rechnet der Browser bei jeder Bewegung die Unschärfe neu, und jedes Glas darüber gleich mit.
- Rahmen um Videos und Bilder haben kein `backdrop-filter`.
- Glas wird beim Hereinscrollen nie durchsichtig gemacht, nur sein Inhalt blendet auf.
- Videos starten erst ab halber Sichtbarkeit, halten unter 15 % an und beginnen nur von vorn, wenn sie ganz weg waren.

## Noch offen

- Die Ambience-Effekte fehlen noch als Video; die Szene muss neu aufgenommen werden.
- Ein Impressum mit Name und Anschrift fehlt (`impressum.html` leitet derzeit nur auf Kontakt weiter).
- Download-Knopf zeigt auf GitHub Releases; solange das Repo privat ist, führt er ins Leere.
