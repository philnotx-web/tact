# Tact

Tact ist eine ruhige Ebene für das Dock, den Schreibtisch und die Menüleiste deines Macs: native Liquid-Glass-Widgets, die erst auffallen, wenn sie gebraucht werden.

Dieser Ordner ist ein lauffähiger Prototyp in Swift (SwiftUI + AppKit). Du baust ihn auf deinem Mac zu `Tact.app` und einer DMG und kannst ihn in Xcode weiterentwickeln.

---

## Schnellstart

1. **Werkzeuge installieren.** Xcode aus dem App Store **oder** nur die Command Line Tools:
   ```bash
   xcode-select --install
   ```
   Mit Xcode 26 oder neuer bekommst du das echte Liquid Glass. Ältere Versionen funktionieren auch, dann nutzt Tact automatisch Vibrancy.

2. **Bauen und installieren.** Im Terminal in diesem Ordner:
   ```bash
   ./build.sh --install
   ```
   Das kompiliert Tact, baut den Now-Playing-Adapter, signiert alles ad-hoc, erstellt `build/Tact-0.1.0.dmg` und kopiert die App nach `/Applications`.

   Andere Varianten:
   ```bash
   ./build.sh          # nur bauen: build/Tact.app und build/Tact-0.1.0.dmg
   ./build.sh --run    # bauen und direkt starten
   UNIVERSAL=1 ./build.sh   # Apple Silicon + Intel (braucht volles Xcode)
   ```

3. **Erlauben, wenn macOS fragt.** Kalender (für „Next Event“) und Automation (nur für den Music/Spotify-Fallback).

---

## Was der Prototyp kann

**Das Tact-Fenster**
- Oben in der Toolbar die drei Segmente **Dock · Widgets · Menu bar**, jedes mit eigener Vorschau auf deinem echten Hintergrundbild.
- Links die **einklappbare General-Seitenleiste**: Appearance, Fonts, Themes, Scenes, Haptics, Shortcuts, System. Unten darin der Szenenwechsler.
- Rechts der **Inspector** mit drei Ebenen: *All → Segment → einzelnes Widget*. Jede Änderung bekommt einen Punkt, Rechtsklick setzt sie auf den geerbten Wert zurück. So kannst du alles anpassen und kommst trotzdem mit einem Klick zum reinen macOS-Look zurück.

**Anpassen**
- Material: Liquid Glass (Regular/Clear), Vibrancy (5 Arten), Solid oder Gradient (zwei Farben + Winkel)
- Tönung: Akzentfarbe, eigene Farbe (auch aus dem Hintergrundbild), Verlauf, Stärke
- Eckenrundung, Rahmen, Schatten, Kontrast (helle/dunkle Schrift)
- Schrift: SF Pro, SF Pro Rounded, New York, SF Mono, jede installierte Schrift und **eigene .otf/.ttf-Dateien**
- Themes: macOS, Clear Glass, Graphite, Aurora, Paper, Midnight sowie Export/Import als `.json`

**Dock**
- Das **Tact-Shelf**: eine Glasleiste mit Live-Kacheln direkt neben dem System-Dock (rechts, links, darüber, in einer Ecke oder frei per ⌥-Ziehen)
- **Now Playing** mit Cover und Fortschritt, beim Darüberfahren Zurück/Play/Weiter, beim Klick ein großer Player. Das funktioniert für Musik **und Videos aus jeder App**, auch YouTube in Safari oder Chrome.
- Kacheln quadratisch oder breit, Vergrößerung beim Darüberfahren, Auto-Hide
- Das **echte Dock-Icon** von Tact zeigt das aktuelle Cover. Rechtsklick darauf bietet Play/Pause, Weiter und Szenen.

**Widgets auf dem Schreibtisch**
- Now Playing, Uhr (mit Tagesfortschritt), Nächster Termin (mit Join-Button für Zoom/Meet/Teams), Batterie, Fokus-Timer, Notiz
- Klein oder mittel, liegen hinter allen Fenstern. Mit **⌥ ziehen** verschieben, magnetisches Einrasten mit Haptik.

**Menüleiste**
- Tact-Symbol mit Menü (Szenen, Ausblenden, Wiedergabe)
- Jedes Widget kann ein eigenes Menüleisten-Item sein („Standup · 12m“, „Song – Artist“). Ein Klick öffnet das volle Widget als Panel.

**Szenen** wie Work, Evening und Present (leer = Präsentationsmodus) speichern, welches Widget wo liegt.

**Kurzbefehle** (funktionieren überall):
| Kurzbefehl | Aktion |
|---|---|
| ⌃⌥⌘ T | Alle Tact-Flächen ein-/ausblenden |
| ⌃⌥⌘ E | Tact-Fenster öffnen |
| ⌃⌥⌘ S | Nächste Szene |
| ⌃⌥⌘ Leertaste | Play/Pause |

---

## Neu seit dem Prototyp (Dezember 2026)

- **Tact Dock:** eine eigene Dock-Leiste mit deinen Apps aus dem macOS-Dock, laufenden Apps, Widgets und Papierkorb. Rechtsklick auf eine App bietet Öffnen, Ausblenden, Im Finder zeigen und Beenden. Mitteilungs-Badges (Discord, WhatsApp, Mail …) erscheinen auf den Icons.
- **macOS-Dock ausblenden:** Tact schaltet das Auto-Hide des System-Docks mit langer Verzögerung ein und stellt deine Werte beim Beenden wieder her.
- **Fenster bleiben über der Leiste:** maximierte und eingerastete Fenster (⌘0, BetterSnapTool, Divvy, macOS-Kacheln) enden über dem Tact Dock. Dafür braucht Tact die Bedienungshilfen (Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen). Liegt im Schlüsselbund das Zertifikat „Tact Local Signing“, signiert `build.sh` damit, und die Freigabe bleibt über Neubauten erhalten. Ohne das Zertifikat wird ad-hoc signiert: Dann nach jedem `./build.sh` den alten Eintrag entfernen und Tact neu hinzufügen.
- **⌘H** blendet nur das Tact-Fenster weich aus. Dock, Widgets und Karten bleiben.
- **Neue Widgets:** Crypto (CoinGecko), Claude Limits (5 Stunden und Woche, über die Anmeldung von Claude Code im Schlüsselbund), Unread (App-Badges) und Equalizer.
- **Neue Materialien:** Paper, Metal, Holo, Live und LCD sowie Körnung und Highlight-Farbe. Dazu die acht Editions von stole.cc als Themes.
- **Neues Tact-Fenster („Studio“):** Dock, Desktop, Menu Bar, Look, Wallpaper und Settings. Das Hintergrundbild lässt sich direkt in Tact wechseln.

### Dazu gekommen

- **Eigene App-Liste im Tact Dock:** Icons per Ziehen sortieren, „Keep in Dock“ und „Remove from Dock“ im Rechtsklick-Menü, Apps aus dem Finder auf die Leiste ziehen. „Use the macOS Dock's Apps“ setzt die Liste zurück.
- **Rechtsklick auf eine App** zeigt ihre Fenster, ein Klick holt genau dieses Fenster. Dateien auf ein Icon ziehen öffnet sie damit, auf den Papierkorb legt sie in den Papierkorb. Neu ist ein **Downloads-Stapel**.
- **Fenster einrasten** mit ⌘0, ⌘1/⌘2, ⌘5–⌘8 (Viertel) und beim Ziehen an Rand oder Ecke, immer über der Leiste. Andere Helfer (BetterSnapTool, Divvy, Cinch, macOS-Kacheln) erkennt Tact als Konflikt.
- **Widgets:** Wetter (Open-Meteo), Zwischenablage, Datei-Ablage, System (CPU, RAM, Netzwerk). Der **Equalizer** folgt dem echten Ton über die Systemaudio-Aufnahme (macOS 14.2+); ohne Erlaubnis läuft ein simulierter Takt.
- **Studio:** neue Einstellungsseiten, Einrichtungsassistent beim ersten Start, Bildschirmwahl für die Leiste (Hauptbildschirm, folgt der Maus, ein bestimmter).
- Fensterposition prüfen: `log stream --predicate 'subsystem == "app.tact"'` zeigt, was Tact mit Fenstern tut.

## In Xcode weiterentwickeln

```bash
open Package.swift
```

Xcode öffnet das Projekt als Swift Package. Mit ▶︎ startest du Tact direkt. Zwei Dinge gibt es dabei nur in der gebauten App (`./build.sh --run`), weil sie das App-Bundle brauchen:
- Now Playing über alle Apps (der Adapter liegt im Bundle). Ohne Bundle fällt Tact auf Music/Spotify zurück.
- Kalenderzugriff (die Berechtigungstexte stehen in der `Info.plist` des Bundles)

Einstellungen liegen in `~/Library/Application Support/Tact/config.json`.

---

## DMG ohne eigenen Build (GitHub)

Wenn du den Ordner in ein GitHub-Repository legst, baut `.github/workflows/build.yml` bei jedem Push automatisch die DMG auf einem Mac in der Cloud. Du findest sie unter **Actions → letzter Lauf → Artifacts**.

Eine heruntergeladene, nicht notarisierte App blockiert macOS beim ersten Start. Öffne dann **Systemeinstellungen → Datenschutz & Sicherheit → „Dennoch öffnen“** oder entferne die Quarantäne:
```bash
xattr -dr com.apple.quarantine /Applications/Tact.app
```
Lokal mit `build.sh` gebaute Apps betrifft das nicht.

---

## Projektstruktur

```
Package.swift              Swift Package (macOS 14+)
build.sh                   Baut Tact.app + DMG
Support/                   Info.plist, App-Icon (+ make_icon.py)
Sources/Tact/
  App/                     Start, AppDelegate, Hauptmenü
  Model/                   Konfiguration, Stil-Vererbung, Widgets, Szenen
  Services/                Now Playing, Kalender, Batterie, Timer, Schriften, Kurzbefehle, Haptik
  Surfaces/                Panels: Dock-Shelf, Desktop-Widgets, Menüleiste, Dock-Icon, Karten
  Views/                   Liquid-Glass-Oberflächen und alle Widgets
  Editor/                  Das Tact-Fenster (Seitenleiste, Segmente, Inspector, General-Seiten)
Vendor/MediaRemoteAdapter  Now-Playing-Adapter (BSD-3-Lizenz)
```

---

## Bekannte Grenzen des Prototyps

- macOS verrät nicht, wo genau das Dock endet. Tact schätzt die Breite aus den Dock-Einstellungen. Feinjustieren kannst du mit den Offset-Reglern oder per ⌥-Ziehen.
- Now Playing über alle Apps nutzt den bewährten MediaRemote-Adapter (getestet bis macOS 27). Sollte Apple das sperren, wechselt Tact automatisch zu Music/Spotify.
- Ad-hoc signiert, nicht notarisiert. Für die Weitergabe an andere brauchst du später einen Apple-Developer-Account.
- Das Widget für Mitteilungen ist bewusst noch nicht drin (siehe Gespräch: braucht eine Machbarkeitsprüfung).

## Nächste Schritte

- Website für Tact (bewusst zurückgestellt)
- Eigene Tastenkürzel aufnehmen, weitere Widgets (Shelf für Dateien, Zwischenablage, Wetter)
- Signieren und Notarisieren für die Weitergabe

---

Now Playing nutzt [MediaRemoteAdapter](https://github.com/ungive/mediaremote-adapter) von Jonas van den Berg (BSD 3-Clause, siehe `Vendor/MediaRemoteAdapter/LICENSE`).
