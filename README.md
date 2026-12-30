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
   Das kompiliert Tact, baut den Now-Playing-Adapter, signiert alles ad-hoc, erstellt `build/Tact-0.1.2.dmg` und kopiert die App nach `/Applications`.

   Andere Varianten:
   ```bash
   ./build.sh          # nur bauen: build/Tact.app und build/Tact-0.1.2.dmg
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
- **Studio:** neue Einstellungsseiten, Bildschirmwahl für die Leiste (Hauptbildschirm, folgt der Maus, ein bestimmter).
- Fensterposition prüfen: `log stream --predicate 'subsystem == "app.tact"'` zeigt, was Tact mit Fenstern tut.
- **Zehn Themes statt siebzehn,** die sich in mehr als der Farbe unterscheiden: macOS, Ghost (fast unsichtbar, Icons schweben frei), Graphite (graue Icons), Paper, Keys (jede App auf einer eigenen Taste), Cyber (scharfe Ecken, Sechsecke, neonfarbene Icons), Silver, Pink Noise, Aero, LCD. Die Vorschau zeigt eine kleine Leiste mit echten App-Icons auf deinem Hintergrundbild.
- **Neue Stil-Optionen unter Look → Details:** Ecken bis „Sharp“, Icons (Color, Mono, Tinted), Layout (One sheet, Keys, Floating), Ringe (Circle, Hexagon, Square). Neues Material „Ghost“.
- **Widgets zwischen den Apps:** ein Widget lässt sich zwischen die Apps ziehen und wieder zurück. Rechtsklick auf ein Widget → **Replace with** tauscht es an derselben Stelle gegen ein anderes.
- **Beenden mit Animation:** das Icon einer beendeten App löst sich auf, sinkt nach unten, blendet aus oder schrumpft (Dock → Quit).
- **Rechtsklick-Menüs wie im macOS-Dock:** öffnen rechts vom Icon, Optionen-Untermenü, ⌥ macht aus Quit ein Force Quit. Finder bietet Downloads, Schreibtisch, Dokumente, Programme, Benutzerordner und iCloud Drive.
- **Downloads** öffnet direkt im Finder; der Rechtsklick zeigt die neuesten Dateien.
- **Neues Widget Volume:** zwölf Stile. Als 3D-Modell: Fader (Mischpult), Hi-Fi (Drehknopf aus Aluminium mit LED-Kranz), Liquid (Glasröhre, die Flüssigkeit schwappt), Marbles (Glasmurmeln, die aufleuchten und hüpfen) und Neon. Gezeichnet: Slider, VU Meter, LED, Wave, Dots, Steps und Knob. Dazu neun Farben, auch aus dem Cover. Die Karte zeigt nur den Ton; „Change Theme“ öffnet eine zweite Seite mit allen Stilen, Pfeilen zum Durchschalten und den Farben. Dasselbe gibt es in den Optionen. Gerechnet wird nur, wenn sich die Lautstärke ändert. Im Dock ziehst du direkt auf der Kachel, ein Klick öffnet die Karte. Du wählst, was es regelt: das ganze System oder eine App (Karte, Rechtsklick „Controls“ oder Optionen). Ein kleines Icon zeigt das Ziel. Musik und Spotify werden über ihren eigenen Regler gesteuert, andere Apps wie Brave über einen Core-Audio-Tap (ab macOS 14.2, braucht „Systemaudio-Aufnahme“).
- **Now Playing:** Beim Songwechsel blendet das neue Cover weich über das alte.
- **Neue Themes nach Linux-Docks:** Glyph (eigene Symbol-Icons, orange Punkte), Ember (hinterleuchtete Icons wie Ubuntus Launcher), Shelf (3D-Glasregal mit Spiegelung), Nightfall (violette Striche) und Daylight (helles Panel, Linien-Icons). Paper, Silver und Pink Noise sind dafür raus.
- **Icons:** neben Farbe, Mono und Getönt jetzt Symbols, Round, Line und Backlit. Die Farbe jeder App kommt aus ihrem Icon. Laufende Apps zeigen Punkt, Strich, Leuchten oder nichts (Details → Running).
- **Dock-Presets:** Theme, Apps samt Reihenfolge und Größe unter einem Namen speichern und umschalten (Studio → Dock → Presets, oder im Tact-Menü in der Menüleiste).
- **Handgemachte Icons („Crafted“):** echte Materialien und eigene Motive statt Symbol-Kacheln: ein Zahnrad auf gelochtem Blech (Einstellungen), ein Luftpostbrief (Mail), ein Papierflieger (Telegram), Sprechblasen auf genähtem Leder (Discord, Nachrichten), ein Messingkompass (Browser), eine Schallplatte mit Tonarm (Last.fm, Spotify), ein Code-Bildschirm (VS Code), Funken in Ton (Claude), eine Schublade aus Nussholz (Finder), ein Karton mit Stempel (Downloads), ein Drahtkorb (Papierkorb), Kalender und Uhr mit Datum und Uhrzeit von heute und mehr. Andere Apps bekommen eine Lackkachel oder ihr eigenes Icon mit Glanz.
- **Neue Themes Showroom und Gallery:** die handgemachten Icons auf einem polierten schwarzen oder weißen Boden, der sie spiegelt (neues Layout „Stage“).
- **Papierschnitt-Icons („Papercut“):** ein zweites handgemachtes Set mit denselben Motiv-Zuordnungen, aber aus Lagen von farbigem Karton geschnitten, mit Papierfaser, leicht unregelmäßigen Kanten und Schatten zwischen den Lagen: ein Tunnel aus Zahnrädern (Einstellungen), ein offener Umschlag mit Brief (Mail), ein gefalteter Papierflieger über Wolken (Telegram), ein Fenster mit farbigen Codestreifen (VS Code), eine Papierblume (Claude), eine Schallplatte in ihrer Hülle (Last.fm, Spotify), ein Kraftpapier-Ordner (Finder), Pfeile in Pfeilen (Downloads), ein Abreißkalender, eine Uhr, ein Block mit Bleistift (Notizen), eine Checkliste (Erinnerungen) und mehr. Andere Apps bekommen ihr Symbol auf Kartonlagen oder ihr eigenes Icon als Sticker.
- **Eigene Looks speichern:** In Studio → Look unter „Your Looks“ den aktuellen Look unter einem Namen sichern (für alles, das Dock, den Schreibtisch oder die Menüleiste) und mit einem Klick wieder anwenden. Rechtsklick zum Aktualisieren, Umbenennen oder Löschen. Die Looks stehen auch im Menü von Tact in der Menüleiste und kommen dort zurück, wo sie gemacht wurden.
- **Neue Themes Atelier und Kraft:** die Papierschnitt-Icons auf cremefarbenem Zeichenpapier oder jedes auf einem eigenen Stück Kraftkarton.
- **Plattenspieler und große Uhr (Noir):** zwei neue Widgets für den Schreibtisch, ohne Karte dahinter. Der Plattenspieler zeigt, was läuft, auf einer Platte, die sich dreht (Cover als Label oder als Bild-Platte). Der Tonarm folgt dem Song vom Rand zum Label, hebt bei Pause ab und schwingt beim nächsten Titel zurück. Vorne sitzen Start/Stopp, Zurück, Weiter, ein Display mit Titel und Zeit und ein Drehknopf für die Lautstärke. Die große Uhr biegt die Zeit aus Röhren aus Licht, groß direkt auf dem Hintergrundbild. Beide gibt es in drei Ausführungen: Graphite, Prism und Light.
- **Themes Obsidian und Prism:** das Mattschwarz des Plattenspielers mit Lichtkante für jede Fläche (neue Materialien Noir und Prism), damit die übrigen Widgets und das Dock dazu passen. Prism bricht die Kante in Farben.
- **Pixelkatze:** eine handgezeichnete Pixelkatze in fünf Fellfarben lebt oben auf dem Dock (ohne Tact Dock am unteren Bildschirmrand). Sie läuft herum, sitzt, putzt sich, schläft, wenn du weg bist, kommt zum Mauszeiger, nickt zur Musik und sagt ab und zu etwas. Ein Klick streichelt sie, Ziehen hebt sie hoch. Einschalten unter Studio → Desktop → Pixel Cat.
- **Claude Limits über Claude Code:** Anthropics Schnittstelle bremst Abfragen stark. Jetzt liest Tact die Limits aus der Statuszeile von Claude Code, die sie nach jeder Antwort mitbekommt (Pro, Max, Ultra). Ein Klick auf „Connect Claude Code“ im Widget oder in seinen Optionen trägt dafür ein kleines Skript als Statuszeile in `~/.claude/settings.json` ein. Daneben bleibt eine Sicherung liegen, und eine eigene Statuszeile wird nicht ersetzt. Die Statuszeile zeigt dann Modell, 5-Stunden- und Wochenlimit.
- **Claude Limits nur noch mit echten Zahlen:** die Schätzung („≈“) ist weg. Tact fragt alle 5 Minuten Claude Code selbst (`claude -p /usage`, das kostet keine Token), auch das, das die Claude-App mitbringt. Klappt das nicht, fragt Tact Anthropic mit der Anmeldung von Claude Code. Dazu kommen die Statuszeile und die Werte, die sich die Claude-App für ihre eigene Anzeige merkt. Die Karte nennt die Uhrzeit der Messung. Ist ein Fenster seitdem neu gestartet, steht dort „–“ statt einer geratenen Zahl. Fehlt die Anmeldung, öffnet „Sign In…“ die Anmeldeseite von Claude Code im Browser; Passwort und Code sieht Tact nie.
- **Equalizer wie bei stole.cc:** zwei Pegel für links und rechts, ein Spektrum aus 24 Bändern (40 Hz bis 16 kHz) mit je 14 Segmenten, Spitzen, die kurz stehen bleiben und dann fallen, eine Hz-Skala und der Titel als Laufband in einer 5×7-Punktschrift. Die Balken springen sofort hoch und fallen mit Schwerkraft. Es gibt drei Looks: Glass (weiß auf der Widget-Fläche), LCD (das orange hinterleuchtete Display von stole.cc) und Bars. Ein Klick wechselt den Look.
- **Visualizer wie im Terminal von stole.cc:** Bars (abgerundete Balken mit fallenden Kappen, Spiegelung und Wellenform), Ring (Spektrum im Kreis um das drehende Cover, Funken bei jedem Kick), Waves (Kämme in die Tiefe), Orb (Drahtgitter-Kugel), Terrain (Drahtgitter-Landschaft mit Ringen) und ASCII. Die Farben kommen aus dem Cover des laufenden Songs: drei Töne, die auf dunklem Glas leuchten und von Song zu Song gleiten. Dafür misst Tact zusätzlich 96 feine Bänder und die Wellenform.
- **Die Uhr als eigenes Element (Studio → Clock):** Die Uhr des iPhone-Sperrbildschirms ist kein Widget mehr, sondern ein eigenes Element mit eigenen Einstellungen:
  - Schrift: Classic, Rounded, Serif, Mono oder jede Schrift auf dem Mac. Stärke und Breite stufenlos per Regler, die Größe per Regler oder mit zwei Fingern direkt auf dem Schreibtisch.
  - Ziffern: westlich, arabisch, Devanagari oder bengalisch.
  - Farbe: Glas, Solid (Farbfelder oder jede Farbe, mit Deckkraft) oder Vibrant (die Farbe kommt vom Hintergrund).
  - Darüber das Datum in fünf Formen, darunter auf Wunsch Now Playing, der nächste Termin oder der Akku. Dazu Ausrichtung, 12/24 Stunden und führende Null.
  - Das Motiv des Hintergrunds steht auf Wunsch vor der Uhrzeit. Im Studio gibt es eine große Vorschau, in der man die Uhr verschiebt (sie rastet in der Mitte ein).
  - Eine Wallpaper-Uhr, die bisher als Widget lief, zieht automatisch mit ihren Einstellungen um.
  - Zwölf Stil-Vorlagen (Glass, Tall, Bold, Serif, Mono, Wide, Sunset, Aurora, Neon, Gold, Vibrant, Ocean) setzen Schrift, Stärke, Breite und Farbe auf einen Klick.
  - Verläufe: zwölf Vorlagen oder zwei eigene Farben, mit Tauschen-Knopf, Richtung und Deckkraft.
  - „Lock position and size“ sperrt Ziehen und Pinch.
  - Weiche Kanten per Regler (etwas Weichheit ist Standard) und „Light and shade“: Licht von oben, Schatten unten und ein weicher Schein hinter den Ziffern, damit sie Tiefe haben. Verläufe gehen sanft ineinander über.
  - Texturen in den Ziffern: Feuer (Flammenzungen und aufsteigende Hitzeschlieren), Glut (glühende Adern in dunkler Kohle), Wasser (mit Wellen, Lichtspielen und Blasen), Polarlicht (wandernde Lichtvorhänge), ein Glanz, der ab und zu darüberzieht, Glitzer und Schnee. Stärke und Tempo sind einstellbar. Die Kacheln im Studio zeigen jede Textur live, und sie ruhen, wenn Tact Strom spart.
- **Themes Pearl und Abalone, alles in 3D:** eine eigene kleine 3D-Engine auf Metal (ohne fertige Modelle und ohne SceneKit) mit einem gemeinsamen Studiolicht.
  - Flächen aus heller oder dunkler Perlmutt-Schale mit poliertem Rand, dazu runde Fortschrittsbalken, Ringe und Perlen als Punkte unter laufenden Apps.
  - Icons „3D“: Tact erkennt das Motiv in jedem App-Icon und hebt es als Relief aus einer gewölbten Kachel. Unter Studio → Dock → „3D Icons“ wählst du, wie sich die Icons unter dem Mauszeiger und beim Start einer App bewegen: Sway, Follow (schaut dem Zeiger nach), Spin, Flip, Hop, Wobble oder Off. Fünf deiner Icons zeigen dort jede Bewegung sofort.
  - Uhr „3D“ (Studio → Clock → Colour): plastische Ziffern aus Perlmutt, Porzellan, Metall, Glas (bricht das Hintergrundbild), Gelee oder Knete, mit Reglern für Tiefe und Fülle. Die Ziffern wenden sich dem Mauszeiger zu, eine neue Minute dreht sich herein. Sechs neue Stile: Pearl, Abalone, Chrome, Balloon, Jelly, Crystal.
  - Widget „Sculpture“: ein Tropfen, der im Takt der Musik pulsiert, ein Knoten oder ein Planetenmodell, dessen Perlen Stunde, Minute und Sekunde anzeigen.
  - Das Wetter-Widget zeigt in jedem Theme 3D-Modelle für Sonne, Wolken, Regen, Schnee, Gewitter, Mond und Nebel.
- **Schreibtisch-Widgets als 3D-Modelle:**
  - **Plattenspieler:** Platte mit Rillen, Plattenteller, Tonarm mit Tonabnehmer, Regler und Tasten sind ein echtes Modell mit Licht und Schatten. Der Arm hebt ab, schwenkt und senkt sich, die Tasten drücken sich ein, der Regler stellt die Lautstärke. Er steht auf der Fläche deiner Widgets oder auf einem eigenen Gehäuse mit schräger Front („Stands on“).
  - **Pets:** die Tiere leben auf einem Stück Wiese mit Häuschen, Apfelbaum, Laterne, Körbchen und Näpfen. Sie laufen, sitzen, spielen mit dem Ball und schlafen. Ein Klick auf ein Tier streichelt es, einer auf den Ball schießt ihn weg, einer auf die Wiese ruft alle her. Das Licht folgt der Uhrzeit, nachts leuchten Laterne und Glühwürmchen. Das alte Pixel-Gehege bleibt unter „Look“ wählbar.
  - **Equalizer „3D“:** Säulen aus farbigem Glas auf spiegelndem Boden, in den Farben des Covers.
  - **Now Playing:** das Cover steht als Scheibe vor dem Widget und neigt sich zum Mauszeiger. Balken und Ringe liegen in den Glas-Themes in einer Rille.
- **Ambience (Studio → Ambience):** leise Bewegung über dem Hintergrundbild, unter Widgets und Fenstern: Staub, Schnee, Glut (Funken über einem schwachen Glühen am Dock), Glühwürmchen, Wellen am unteren Rand oder Fische als Silhouetten. Menge, Tempo und Sichtbarkeit sind per Regler einstellbar; die Farbe kommt vom Hintergrund, ist weiß oder frei gewählt. Jeder Partikel ist eine eigene kleine Ebene mit gedrosselter Bildrate, damit macOS nur die Stellen neu zeichnet, an denen sich etwas bewegt. Die Effekte ruhen, wenn Tact ausgeblendet ist oder Strom spart. Widget-Animationen (Equalizer, Gehege) ruhen außerdem, solange Fenster sie ganz verdecken.
- **Studio im Apple-Design:** eine schwebende Seitenleiste aus Liquid Glass wie in macOS 26, mit Suche, farbigen Symbol-Kacheln, Gruppen und der Szene oben. Die Seiten haben große Titel, gruppierte Abschnitte mit Haarlinien zwischen den Zeilen und Segment-Schalter mit gleitender Markierung. Neue Seiten sind „Clock“ und „Gadgets“ (die Pixelkatze).
- **Liquid Glass wie bei Apple (Theme „Vitrine“, Material „Liquid“):** Schreibtisch-Widgets zeigen dein echtes Hintergrundbild durch das Glas, leicht vergrößert, gefrostet, satter und heller. Dazu kommen ein weißer Schleier, ein Glanz, ein weiches Leuchten am Rand und eine Lichtkante oben links und unten rechts, nach dem Rezept von [vitrine](https://github.com/Acarfilms/vitrine). Das Glas folgt beim Ziehen live mit. Im Dock und in Karten nimmt es die echte Unschärfe dahinter.
- **Wallpaper-Uhr:** die Uhr des iPhone-Sperrbildschirms auf dem Mac, mit hohen, schmalen, dünnen Ziffern aus Liquid Glass und dem Datum darüber. Mit „Depth“ stellt Apples Vision-Framework das Motiv deines Hintergrundbilds frei und legt es vor die Uhrzeit.
- **Alles auf einem Raster:** Plattenspieler (klein 164×164 nur die Platte, groß 344×344) und Pets (164×164 oder 344×164, randlos wie ein Foto-Widget) haben jetzt die Größen der anderen Widgets. Der Plattenspieler steht auf der Fläche deiner Widgets; der schwarze Noir-Sockel ist eine Option.
- **Wochenlimit in Tagen:** Countdowns ab einem Tag stehen als „1d 19h“ statt „43h“.
- **Pets:** ein Gehege von oben als Widget, in Pixel-Art: Wiese, Holzzaun, Körbchen, Näpfe, Ball und Busch. Darin leben bis zu vier Tiere: Katze (im Fell der Pixelkatze), Hund, Hase, Küken und ein kleiner Claude-Bot, der über seiner Ladestation schwebt. Sie laufen herum, setzen sich, schlafen nachts im Körbchen, schauen dich an, sobald der Mauszeiger übers Gehege kommt, und hüpfen mit einem Herz, wenn du sie anklickst.
- **Widgets im Dock bleiben, wo sie sind:** Ziehen bedient das Widget, angeordnet wird im Studio (Dock-Seite). Apps und Downloads lassen sich im Dock weiter verschieben.
- **Crypto** in US-Dollar mit Coin-Logos (in Themes mit Highlight-Farbe eingefärbt), zwölf Coins und eine 24-Stunden-Kurve ab dem ersten Laden.
- **Claude Limits:** liest die Anmeldung von Claude Code über das `security`-Werkzeug (keine Nachfrage nach jedem Neubau), zeigt klare Hinweise statt einer leeren Karte und friert Tact nicht mehr ein, während macOS nach dem Schlüsselbund fragt.
- **Karten von Dock-Widgets** öffnen wieder sichtbar (vorher 0 × 0 Punkte groß).
- **Songtexte („Lyrics“):** ein Widget wie die Textansicht von Apple Music. Die gesungene Zeile steht groß und weiß da, die anderen warten grau und unscharf und rücken nacheinander nach. Der Hintergrund kommt aus den Farben des Covers.
  - **Im Dock:** nur die aktuelle Zeile, immer ganz und so groß wie möglich, darunter die nächste, wenn noch Platz ist. In Pausen leuchten drei Punkte nacheinander auf. Ein Klick öffnet die Karte mit dem ganzen Text.
  - **Auf dem Schreibtisch:** „Cover and words“ (704×344) mit Cover, Fortschritt und Tasten links, oder „Words“ (344×344). Scrollen blättert durch den Text, ein Klick auf eine Zeile springt im Lied dorthin.
  - **Woher:** Text und Zeiten kommen von LRCLIB, einer freien, offenen Sammlung. Tact schickt dafür Titel und Künstler, nur solange ein Lyrics-Widget an ist, und nie für Videos im Browser. Gefundene Texte bleiben im Cache.
  - **Leistung:** Jede Zeile wird einmal gezeichnet, danach bewegt sie Core Animation. Tact selbst hat dabei nichts zu tun (gemessen rund 0,1 % eines Kerns).
- **Dankefenster und Einweisung beim ersten Start:** ein eigenes Fenster mit einem Danke und vier kurzen Seiten zu Dock, Schreibtisch, Menüleiste und den zwei Freigaben, mit echten Vorschauen auf dem eigenen Hintergrundbild. macOS fragt erst auf der letzten Seite nach den Bedienungshilfen. Danach öffnet sich das Studio. Noch einmal ansehen: Studio → Settings → System → „Show the Welcome Tour“.
- `swift Tools/wallpapers.swift build/wallpapers` zeichnet das Hintergrundbild „tact.“ (4K, 1440p, 5K) und drei Farbflächen.

## Sicherheit

- **Kein fremder Code in Tact:** `build.sh` signiert mit gehärteter Laufzeit (Hardened Runtime) und bricht ab, wenn sie fehlt. `Support/Tact.entitlements` nennt nur, was Tact braucht: Music und Spotify steuern, Ton anderer Apps, Kalender.
- **Hilfsprogramme ohne Tacts Rechte:** den Now-Playing-Adapter und Claude Code startet `Services/Program.swift` so, dass macOS sie für sich beurteilt, mit frischer Umgebung.
- **Netz nur über `Services/Web.swift`:** nur https, keine Cookies, nichts auf der Platte, Größe begrenzt. Mit einer Anmeldung folgt Tact keiner Umleitung.
- **Alles von außen geht durch `Services/Outside.swift`:** Songdaten, Bilder, Songtexte, Kalender-Links und Theme-Dateien. Aus Einladungen öffnen sich nur Webseiten und Meeting-Apps.
- **Demo-Modus** (`TACT_DEMO`, …) gibt es nur in Builds mit `./build.sh --dev`, nie in der DMG.

## Videos für die Website aufnehmen

`tact-capture` nimmt echte Videos von Tact auf: die echte Leiste, das echte Studio, echte Mausbewegungen. Damit die Videos auch beim Ranzoomen scharf bleiben, legt das Tool für die Aufnahme ein unsichtbares Retina-Display an (2560 × 1440 pt mit 5120 × 2880 px). Aufgenommen werden nur Tact und das Hintergrundbild: keine anderen Fenster, keine Menüleiste.

```bash
./build.sh --dev                             # nur dieser Build hat den Demo-Modus
swift build -c release --product tact-capture
open --env TACT_DEMO=1 build/Tact.app        # Tact im Demo-Modus starten
.build/release/tact-capture scenes           # Szenen anzeigen
.build/release/tact-capture rehearse intro   # Szene nur abspielen, ohne Aufnahme
.build/release/tact-capture record all --out captures
```

- Szenen: `intro`, `appear`, `themes`, `widgets`, `rearrange`, `menu`, `quit`, `studio`, `wallpaper`, `snap`. Pro Szene entsteht eine `.mov` in 60 fps (HEVC, mit `--codec prores` als ProRes 422 HQ).
- `wallpaper` braucht die Bilder aus `swift Tools/wallpapers.swift build/wallpapers`; `quit` öffnet den Rechner versteckt und nur, wenn er nicht schon läuft.
- Der Mac muss entsperrt sein; während der Aufnahme bewegt Tact die Maus selbst, also Finger weg.
- Danach ist alles wie vorher: Leiste zurück, Einstellungen zurück (Sicherung: `config.before-demo.json`).
- `--main` nimmt den echten Hauptbildschirm auf, `--cursor on|off` überschreibt, ob der Zeiger zu sehen ist.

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
