# Website für tact (tact.my)

Statische Seiten ohne Build und ohne fremde Server, auf Englisch (oben) und Deutsch (`de/`): `index.html`, `features.html`, `download.html` und `contact.html`, dazu `style.css` und `site.js`. `funktionen.html` und `impressum.html` leiten nur auf die neuen Namen weiter.

- **Marke:** „tact“ immer klein. Die Wortmarke (`.wm`) trägt den Punkt und den Strich aus dem App-Symbol: Der Punkt steht auf der Grundlinie, der Strich liegt darunter. Das App-Symbol selbst liegt als `media/icon.png` (512 px), `media/icon-180.png` (Touch-Icon) und `media/icon.svg` (Favicon) bei, verkleinert aus `Support/AppIcon.png`.
- **Farbwelten:** Weiß (hell wie das App-Symbol), Glut, Lagune, Lavendel, Violett und Nacht, als Punkte oben rechts und unten im Fuß. Ohne eigene Wahl folgt die Seite dem System: hell ergibt Weiß, dunkel ergibt Glut. Die Wahl bleibt im Browser gespeichert.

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

## Videos

Alle Videos in `media/` sind aus den 5K-Aufnahmen vom 16.12.2026 geschnitten (`build/captures/v2`, aufgenommen mit `tact-capture record … ` auf dem unsichtbaren Bildschirm). Die Schnittliste steht in `tools/edits.py`: pro Clip eine Folge kurzer Einstellungen mit Keyframes für Zooms.

```bash
python3 tools/edits.py
swiftc -O tools/cut.swift -o /tmp/tact-cut && /tmp/tact-cut tools/edits.json        # alle Clips
/tmp/tact-cut tools/edits.json reel looks                                            # nur einzelne
```

## Gegen Flimmern

- Der Hintergrund besteht aus radialen Verläufen, nicht aus `filter: blur()`; sonst rechnet der Browser bei jeder Bewegung die Unschärfe neu, und jedes Glas darüber gleich mit.
- Rahmen um Videos und Bilder haben kein `backdrop-filter`.
- Glas wird beim Hereinscrollen nie durchsichtig gemacht, nur sein Inhalt blendet auf.
- Videos starten erst ab halber Sichtbarkeit, halten unter 15 % an und beginnen nur von vorn, wenn sie ganz weg waren.

## Noch offen

- Ein Impressum mit Name und Anschrift fehlt (`impressum.html` leitet derzeit nur auf Kontakt weiter).
- Download-Knopf zeigt auf GitHub Releases; solange das Repo privat ist, führt er ins Leere.
