# Website für Tact

Statische Seiten ohne Build und ohne fremde Server: `index.html`, `funktionen.html`, `download.html` und `impressum.html`, dazu `style.css` und `site.js`. Hintergrund ist ein weicher Farbverlauf mit fünf Farbwelten (Punkte oben rechts), die Wahl bleibt im Browser gespeichert.

## Ansehen

```bash
cd website && python3 -m http.server 4173
```

## Seiten ändern

Die Seiten entstehen aus `tools/pages.py` (gemeinsamer Kopf, Leiste und Fuß):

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

## Noch offen

- Impressum: Name und Anschrift eintragen (in der Akzentfarbe markiert).
- Download-Knopf zeigt auf GitHub Releases; solange das Repo privat ist, führt er ins Leere.
