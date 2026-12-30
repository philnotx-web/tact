#!/usr/bin/env python3
"""Baut die Seiten auf Englisch (oben) und Deutsch (Ordner de/) aus einem Rahmen.

    python3 tools/pages.py
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
SITE = os.path.dirname(HERE)
SITE_URL = "https://tact.my/"
VERSION = "0.1.2"   # wie CFBundleShortVersionString in Support/Info.plist

# Die Wortmarke: „tact“ klein, mit dem Punkt und dem Strich aus dem App-Symbol.
# Der Punkt steht auf der Grundlinie, der Strich liegt darunter (siehe .wm in style.css).
WM = '<span class="wm"><span class="wm__w">tact<i></i></span></span>'

UI = {
    "en": dict(versions="Versions", contact="Contact", get="Download", skip="Skip to content", colour="Colours", agenda="On this page",
               all="All functions", compare="Difference", dock="Dock", widgets="Widgets", menubar="Menu bar", ambience="Ambience", studio="Studio"),
    "de": dict(versions="Versionen", contact="Kontakt", get="Laden", skip="Zum Inhalt", colour="Farbwelt", agenda="Auf dieser Seite",
               all="Alle Funktionen", compare="Unterschied", dock="Dock", widgets="Widgets", menubar="Menüleiste", ambience="Ambience", studio="Studio"),
}
AGENDA = ["compare", "dock", "widgets", "menubar", "ambience", "studio"]


def adresse(lang, name=""):
    """Kurze Adressen ohne .html: /, /download, /de, /de/download (vercel.json leitet die alten um)."""
    return "/" + "/".join(x for x in ("de" if lang == "de" else "", name) if x)


def page(lang, file, title, description, body, start=False):
    u = UI[lang]
    name = "" if file == "index.html" else file[:-5]
    andere = "de" if lang == "en" else "en"
    heim = adresse(lang)

    def full(lng):
        return SITE_URL.rstrip("/") + adresse(lng, name)

    here = "" if start else heim
    agenda = "".join(f'<a href="{here}#{k}">{u[k]}</a>' for k in AGENDA)
    html = f"""<!DOCTYPE html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<meta name="description" content="{description}">
<meta name="color-scheme" content="light dark">
<link rel="canonical" href="{full(lang)}">
<link rel="alternate" hreflang="{andere}" href="{full(andere)}">
<link rel="alternate" hreflang="x-default" href="{full('en')}">
<link rel="icon" href="/media/icon.svg" type="image/svg+xml">
<link rel="apple-touch-icon" href="/media/icon-180.png">
<meta property="og:site_name" content="tact.my">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{description}">
<meta property="og:url" content="{full(lang)}">
<meta property="og:image" content="{SITE_URL}media/start.jpg">
<script>(function(r){{r.classList.add("js");try{{var t=localStorage.getItem("tact-theme");if(t&&t!=="weiss")r.dataset.theme=t}}catch(e){{}}}})(document.documentElement)</script>
<link rel="stylesheet" href="/style.css">
<script src="/site.js" defer onerror="document.documentElement.classList.remove('js')"></script>
</head>
<body>
<a class="skip" href="#main">{u['skip']}</a>
<div class="aura" aria-hidden="true"><i></i><i></i><i></i></div>

<header class="nav{' nav--oben' if start else ''}">
  <a class="nav__marke" href="{heim}" aria-label="tact.my">{WM}</a>
  <div class="nav__achse">
    <nav class="nav__agenda" aria-label="{u['agenda']}">{agenda}</nav>
    <div class="swatches" role="group" aria-label="{u['colour']}"></div>
    <a class="lang" href="{adresse(andere, name)}" hreflang="{andere}" lang="{andere}" aria-label="{'Deutsch' if lang == 'en' else 'English'}">{'DE' if lang == 'en' else 'EN'}</a>
    <a class="btn btn--small" href="{adresse(lang, 'download')}">{u['get']}</a>
  </div>
</header>

<main id="main">
{body}
</main>

<footer class="foot">
  <a class="foot__marke" href="{heim}" aria-label="tact.my">{WM}</a>
  <a href="{adresse(lang, 'features')}">{u['all']}</a>
  <a href="{adresse(lang, 'download')}#versions">{u['versions']}</a>
  <a href="{adresse(lang, 'contact')}">{u['contact']}</a>
</footer>
</body>
</html>
"""
    folder = SITE if lang == "en" else os.path.join(SITE, "de")
    os.makedirs(folder, exist_ok=True)
    with open(os.path.join(folder, file), "w") as f:
        f.write(html)


KAPITEL = json.load(open(os.path.join(HERE, "kapitel.json")))


def quellen(name):
    # HEVC, wo es geht; alle anderen Browser nehmen H.264.
    return (f'<source src="/media/{name}.hevc.mp4" type=\'video/mp4; codecs="hvc1.1.6.L153.B0"\'>'
            f'<source src="/media/{name}.mp4" type="video/mp4">')


# ---------- Texte ----------

T = {
 "en": dict(
  title="tact.my – your Mac, the way you want it",
  desc="tact is a macOS app for the Dock, desktop and windows: live widgets in the Dock and on the desktop, 21 looks, menu bar items, ambience and a Studio to set it all up.",
  pitch="A macOS app that makes your Dock, desktop and windows the way you always wanted them. <b>Highly customizable.</b>",
  get="Download for Mac", start_v="A desktop with tact: large clock, music, turntable, and a Dock with live widgets.",
  main="Main functions",
  cmp_t="The difference", cmp_alt_a="A freshly installed macOS: plain wallpaper and the standard Dock.", cmp_alt_b="The same Mac with tact: large clock, widgets on the desktop and live widgets in the Dock.",
  cmp=[("Dock", "Apps, folders, Trash", "Also music, lyrics, volume and live numbers"),
       ("Desktop", "Wallpaper and Apple’s widgets", "Large clock, turntable, equalizer, clipboard"),
       ("Menu bar", "Clock and status icons", "Also your song and the next event"),
       ("Look", "Set by Apple", "21 looks, or one of your own")],
  fn=dict(
   dock=("The Dock with widgets, volume and changing looks.", None, [
    ("widgets", "Widgets in the Dock", "Music, lyrics, Claude limits and crypto prices sit next to your apps. One click opens the full card."),
    ("volume", "Volume", "Drag the level right in the Dock, for the whole Mac or for a single app. Twelve styles."),
    ("looks", "Looks", "21 to start from. Then change material, colour, corners, font and icons until it is yours.")]),
   widgets=("The camera moves across the widgets on the desktop.", None, [
    ("music", "Music", "Cover, progress and controls for Apple Music, Spotify or a video in the browser."),
    ("equalizer", "Equalizer", "Moves with whatever is playing."),
    ("clock", "Clock", "Large on your wallpaper, in any font, size and colour."),
    ("claude", "Claude limits", "What is left of your five hours and your week."),
    ("clipboard", "Clipboard", "The last things you copied. One click copies them again."),
    ("turntable", "Turntable", "Plays your current song on a record, with working buttons.")]),
   menubar=("The next event, the song and the system load in the menu bar, then the tact menu.", None, [
    ("items", "Live items", "Your song, the next event, battery or system load, right next to the clock."),
    ("menu", "Switch setups", "Scenes, Dock presets and saved looks from the tact icon.")]),
   ambience=("Snow, embers, fireflies, fish, waves and dust over the wallpaper.", "Moves quietly over your wallpaper, behind your windows.", [
    ("snow", "Snow", ""), ("embers", "Embers", ""), ("fireflies", "Fireflies", ""), ("fish", "Fish", ""), ("waves", "Waves", ""), ("dust", "Dust", "")])),
  studio_l="One window for everything tact does.",
  shots=[("s-dock", "Dock"), ("s-desktop", "Desktop"), ("s-look", "Look"), ("s-ambience", "Ambience"), ("s-wallpaper", "Wallpaper")],
  shot_alt="The {} page of the tact Studio.",
 ),
 "de": dict(
  title="tact.my – dein Mac, wie du ihn willst",
  desc="tact ist eine App für macOS für Dock, Schreibtisch und Fenster: lebendige Widgets im Dock und auf dem Schreibtisch, 21 Looks, Menüleiste, Ambience und ein Studio für alles.",
  pitch="Eine App für macOS, die Dock, Schreibtisch und Fenster so macht, wie du sie immer haben wolltest. <b>Bis ins Detail anpassbar.</b>",
  get="Für Mac laden", start_v="Ein Schreibtisch mit tact: große Uhr, Musik, Plattenspieler und ein Dock mit lebendigen Widgets.",
  main="Hauptfunktionen",
  cmp_t="Der Unterschied", cmp_alt_a="Ein frisch installiertes macOS: Hintergrundbild und das normale Dock.", cmp_alt_b="Derselbe Mac mit tact: große Uhr, Widgets auf dem Schreibtisch und lebendige Widgets im Dock.",
  cmp=[("Dock", "Apps, Ordner, Papierkorb", "Dazu Musik, Songtext, Lautstärke und Live-Zahlen"),
       ("Schreibtisch", "Hintergrundbild und Apples Widgets", "Große Uhr, Plattenspieler, Equalizer, Zwischenablage"),
       ("Menüleiste", "Uhr und Statussymbole", "Dazu dein Song und der nächste Termin"),
       ("Look", "Von Apple vorgegeben", "21 Looks oder dein eigener")],
  fn=dict(
   dock=("Das Dock mit Widgets, Lautstärke und wechselnden Looks.", None, [
    ("widgets", "Widgets im Dock", "Musik, Songtext, Claude Limits und Krypto-Kurse sitzen neben deinen Apps. Ein Klick öffnet die ganze Karte."),
    ("volume", "Lautstärke", "Direkt im Dock ziehen, für den ganzen Mac oder für eine einzelne App. Zwölf Stile."),
    ("looks", "Looks", "21 zum Anfangen. Dann Material, Farbe, Ecken, Schrift und Icons ändern, bis es deiner ist.")]),
   widgets=("Die Kamera fährt über die Widgets auf dem Schreibtisch.", None, [
    ("music", "Musik", "Cover, Verlauf und Steuerung für Apple Music, Spotify oder ein Video im Browser."),
    ("equalizer", "Equalizer", "Bewegt sich zu dem, was gerade läuft."),
    ("clock", "Uhr", "Groß auf dem Hintergrundbild, in jeder Schrift, Größe und Farbe."),
    ("claude", "Claude Limits", "Was von deinen fünf Stunden und deiner Woche noch übrig ist."),
    ("clipboard", "Zwischenablage", "Was du zuletzt kopiert hast. Ein Klick kopiert es noch mal."),
    ("turntable", "Plattenspieler", "Spielt deinen Song auf Platte, mit Tasten, die funktionieren.")]),
   menubar=("Der nächste Termin, der Song und die Systemlast in der Menüleiste, dann das Menü von tact.", None, [
    ("items", "Live-Anzeigen", "Dein Song, der nächste Termin, Akku oder Systemlast, direkt neben der Uhr."),
    ("menu", "Aufbau wechseln", "Szenen, Dock-Vorlagen und gespeicherte Looks über das tact Symbol.")]),
   ambience=("Schnee, Glut, Glühwürmchen, Fische, Wellen und Staub über dem Hintergrundbild.", "Zieht leise über dein Hintergrundbild, hinter deinen Fenstern.", [
    ("snow", "Schnee", ""), ("embers", "Glut", ""), ("fireflies", "Glühwürmchen", ""), ("fish", "Fische", ""), ("waves", "Wellen", ""), ("dust", "Staub", "")])),
  studio_l="Ein Fenster für alles, was tact kann.",
  shots=[("s-dock", "Dock"), ("s-desktop", "Schreibtisch"), ("s-look", "Look"), ("s-ambience", "Ambience"), ("s-wallpaper", "Hintergrund")],
  shot_alt="Die Seite {} im Studio von tact.",
 ),
}


def funktion(key, i, name, eintrag):
    """Eine Hauptfunktion: Name zum Aufklappen, darunter ihre Teile. Teile mit Kapitel springen im Video."""
    _, satz, teile = eintrag
    zeiten = dict(KAPITEL[key]["kapitel"]) if key in KAPITEL else {}
    lis = ""
    for k, titel, text in teile:
        p = f"<p>{text}</p>" if text else ""
        lis += (f'<li><button type="button" data-t="{zeiten[k]}">{titel}</button>{p}</li>' if k in zeiten else f'<li class="fest"><b>{titel}</b>{p}</li>')
    dauer = f' data-dauer="{KAPITEL[key]["dauer"]}"' if zeiten else ""
    kurz = "" if any(t[2] for t in teile) else ' class="kurz"'
    auf = str(i == 0).lower()
    return f"""
      <div class="fn" id="{key}">
        <h3><button type="button" aria-expanded="{auf}" aria-controls="{key}-auf">{name}</button></h3>
        <div class="fn__auf" id="{key}-auf"><div>{f'<p class="fn__satz">{satz}</p>' if satz else ''}<ul{kurz}{dauer}>{lis}</ul></div></div>
      </div>"""


def landing(lang):
    t, u = T[lang], UI[lang]
    keys = ["dock", "widgets", "menubar", "ambience"]
    liste = "".join(funktion(k, i, u[k], t["fn"][k]) for i, k in enumerate(keys))
    buehne = ""
    for i, k in enumerate(keys):
        an = " an" if i == 0 else ""
        label = t["fn"][k][0]
        if k in KAPITEL:
            buehne += f'<video class="{an.strip()}" data-fn="{k}" muted loop playsinline preload="none" poster="/media/f-{k}.jpg" aria-label="{label}">{quellen("f-" + k)}</video>'
        else:
            buehne += f'<img class="{an.strip()}" data-fn="{k}" src="/media/f-{k}.jpg" alt="{label}" loading="lazy">'
    diff = "".join(f'<div><dt>{a}</dt><dd>{b}</dd><dd class="neu">{c}</dd></div>' for a, b, c in t["cmp"])
    tabs = "".join(f'<button type="button" data-bild="/media/{n}.jpg" data-alt="{t["shot_alt"].format(c)}" aria-pressed="{str(i == 0).lower()}">{c}</button>' for i, (n, c) in enumerate(t["shots"]))
    # Jeder Abschnitt ist ein Kapitel auf demselben Raster: Titel, Bild, Text (siehe .kapitel in style.css)
    body = f"""
  <section class="kapitel start" id="start" aria-label="tact">
    <h1><img src="/media/icon.png" width="128" height="128" alt="">{WM}</h1>
    <div class="bild start__bild">
      <img src="/media/start.jpg" alt="" fetchpriority="high">
      <video data-auto muted loop playsinline preload="auto" aria-label="{t['start_v']}">{quellen("start")}</video>
    </div>
    <div class="text">
      <p>{t['pitch']}</p>
      <a class="btn" href="{adresse(lang, 'download')}">{t['get']}</a>
    </div>
  </section>

  <section class="kapitel vergleich" id="compare" aria-labelledby="compare-h">
    <h2 id="compare-h">{t['cmp_t']}</h2>
    <figure class="bild">
      <div class="regler">
        <img src="/media/vorher.jpg" alt="{t['cmp_alt_a']}" loading="lazy">
        <img class="nachher" src="/media/nachher.jpg" alt="{t['cmp_alt_b']}" loading="lazy">
        <span class="regler__linie"><span></span></span>
        <input type="range" min="0" max="100" value="50" step="0.1" aria-label="macOS / tact">
      </div>
      <figcaption><span>macOS</span>{WM}</figcaption>
    </figure>
    <dl class="text">{diff}</dl>
  </section>

  <section class="kapitel funktionen" id="functions" aria-labelledby="functions-h">
    <h2 id="functions-h">{t['main']}</h2>
    <div class="bild buehne">{buehne}</div>
    <div class="text">{liste}
    </div>
  </section>

  <section class="kapitel studio" id="studio" aria-labelledby="studio-h">
    <h2 id="studio-h">{u['studio']}</h2>
    <div class="bild studio__bild"><img src="/media/{t['shots'][0][0]}.jpg" alt="{t['shot_alt'].format(t['shots'][0][1])}" width="1800" height="1248" loading="lazy"></div>
    <div class="text">
      <p>{t['studio_l']}</p>
      <div class="studio__tabs" role="group" aria-label="{u['studio']}">{tabs}</div>
    </div>
  </section>

  <section class="kapitel zeile" id="get" aria-labelledby="get-h">
    <h2 id="get-h">{D[lang]['head']}</h2>
    <div class="laden"><a class="btn" href="{adresse(lang, 'download')}">{t['get']}</a><p>{D[lang]['meta']}</p></div>
  </section>"""
    page(lang, "index.html", t["title"], t["desc"], body, start=True)


# ---------- Alle Funktionen, als Liste ----------

F = {
 "en": dict(title="All functions – tact.my", head="All functions", desc="Everything tact does today: Dock, widgets, menu bar, ambience, looks, windows and the Studio.",
  groups=[
   ("Dock", ["Apps, widgets, Downloads and the Trash in one bar", "Badges from Mail, Discord, WhatsApp", "Right-click for folders and windows", "Five ways to appear, three ways an app leaves", "Save setups as presets"]),
   ("Widgets", ["Music, lyrics, equalizer, turntable", "Clock, weather, next event, battery", "Clipboard, note, file shelf, focus timer", "Claude limits, crypto prices, unread, system load"]),
   ("Menu bar", ["Song, next event, battery, system load", "Scenes, presets and looks from the tact icon", "Short, medium or long text"]),
   ("Ambience", ["Snow, embers, fireflies, fish, waves, dust", "Amount, speed and visibility", "In the colours of your wallpaper"]),
   ("Looks", ["21 looks to start from", "Material, tint, corners, borders, font, icons", "One for everything or one per place", "Save and share your own"]),
   ("Volume", ["Twelve styles, nine colour gradients", "In the colours of the cover, if you like", "One level for each app"]),
   ("Windows", ["<kbd>⌘1</kbd> left, <kbd>⌘2</kbd> right, <kbd>⌘0</kbd> full", "Always ends above the Dock"]),
   ("Shortcuts", ["<kbd>⌃⌥⌘T</kbd> show or hide everything", "<kbd>⌃⌥⌘E</kbd> Studio", "<kbd>⌃⌥⌘S</kbd> next scene", "<kbd>⌃⌥⌘ Space</kbd> play and pause"]),
  ]),
 "de": dict(title="Alle Funktionen – tact.my", head="Alle Funktionen", desc="Alles, was tact heute kann: Dock, Widgets, Menüleiste, Ambience, Looks, Fenster und das Studio.",
  groups=[
   ("Dock", ["Apps, Widgets, Downloads und Papierkorb in einer Leiste", "Badges von Mail, Discord, WhatsApp", "Rechtsklick für Ordner und Fenster", "Fünf Auftritte, drei Arten, wie eine App geht", "Aufbauten als Vorlagen speichern"]),
   ("Widgets", ["Musik, Songtext, Equalizer, Plattenspieler", "Uhr, Wetter, nächster Termin, Akku", "Zwischenablage, Notiz, Dateiablage, Fokus-Timer", "Claude Limits, Krypto-Kurse, Ungelesenes, Systemlast"]),
   ("Menüleiste", ["Song, nächster Termin, Akku, Systemlast", "Szenen, Vorlagen und Looks über das tact Symbol", "Kurzer, mittlerer oder langer Text"]),
   ("Ambience", ["Schnee, Glut, Glühwürmchen, Fische, Wellen, Staub", "Menge, Tempo und Sichtbarkeit", "In den Farben deines Hintergrundbilds"]),
   ("Looks", ["21 Looks zum Anfangen", "Material, Tönung, Ecken, Rahmen, Schrift, Icons", "Einer für alles oder einer pro Ort", "Eigene speichern und teilen"]),
   ("Lautstärke", ["Zwölf Stile, neun Farbverläufe", "Auf Wunsch in den Farben des Covers", "Eine Lautstärke für jede App"]),
   ("Fenster", ["<kbd>⌘1</kbd> links, <kbd>⌘2</kbd> rechts, <kbd>⌘0</kbd> ganz", "Enden immer über dem Dock"]),
   ("Kurzbefehle", ["<kbd>⌃⌥⌘T</kbd> alles ein- und ausblenden", "<kbd>⌃⌥⌘E</kbd> Studio", "<kbd>⌃⌥⌘S</kbd> nächste Szene", "<kbd>⌃⌥⌘ Leertaste</kbd> Play und Pause"]),
  ]),
}


def features(lang):
    f = F[lang]
    gruppen = "".join(f"""
  <section class="kapitel zeile">
    <h2>{t}</h2>
    <ul class="liste">{"".join(f"<li>{x}</li>" for x in items)}</ul>
  </section>""" for t, items in f["groups"])
    page(lang, "features.html", f["title"], f["desc"], f"""
  <header class="kapitel kopf"><h1>{f['head']}</h1></header>{gruppen}""")


# ---------- Download ----------

LOG = {
 "en": [("Security", "2026-12-30", "30 December 2026", ["Other software can no longer load code into tact and use its permissions.", "Claude Code’s sign-in is no longer kept in tact’s cache. Old copies are deleted on first launch.", "Links from calendar invitations only open web pages and meeting apps."]),
        ("Welcome tour", "2026-12-29", "29 December 2026", ["A thank-you window and a short tour on first launch.", "macOS asks for Accessibility at the end of the tour, not at launch.", "The next event shows a calendar symbol in the Dock until Calendar is allowed."]),
        ("Lyrics", "2026-12-25", "25 December 2026", ["Lyrics widget: the line being sung in the Dock, the whole song on the desktop.", "Claude limits show only real numbers, with sign-in from the widget.", "Music and Spotify follow the volume while you drag.", "Uses less memory and processor time."]),
        ("3D widgets and volume", "2026-12-22", "22 December 2026", ["Turntable, pets and equalizer as 3D models.", "Nine new volume styles and colour gradients.", "Looks chosen for everything reach the Dock too."]),
        ("Pearl and Abalone", "2026-12-21", "21 December 2026", ["Two themes in mother-of-pearl.", "App icons, clock and sculptures in real 3D.", "Choose how the 3D icons move."]),
        ("Clock and ambience", "2026-12-16", "16 December 2026", ["Ambience on the desktop: dust, snow, embers, fireflies, waves and fish.", "Textures in the clock's digits, soft edges, light and shade.", "Drag an app up out of the Dock to remove it.", "The Studio in the Apple design."]),
        ("Liquid Glass", "2026-12-15", "15 December 2026", ["The Vitrine theme with real Liquid Glass.", "Widgets on the iPhone grid, an equalizer with new visualizers.", "The desktop fits smaller screens."]),
        ("Claude, pets and a turntable", "2026-12-14", "14 December 2026", ["Claude limits through Claude Code's status line.", "A garden with pets and a pixel cat on the Dock.", "Turntable, new themes, volume per app."]),
        ("tact Dock", "2026-12-11", "11 December 2026", ["Its own Dock with apps, widgets and the bin.", "Windows snap into place above the Dock.", "Widgets for crypto, Claude limits, unread and an equalizer."])],
 "de": [("Sicherheit", "2026-12-30", "30. Dezember 2026", ["Andere Programme können keinen Code mehr in tact laden und seine Freigaben mitbenutzen.", "Die Anmeldung von Claude Code liegt nicht mehr im Zwischenspeicher von tact. Alte Kopien werden beim ersten Start gelöscht.", "Links aus Kalendereinladungen öffnen nur Webseiten und Meeting-Apps."]),
        ("Einweisung", "2026-12-29", "29. Dezember 2026", ["Ein Dankefenster und eine kurze Einweisung beim ersten Start.", "macOS fragt erst am Ende der Einweisung nach den Bedienungshilfen, nicht schon beim Start.", "Der nächste Termin zeigt im Dock ein Kalendersymbol, bis der Kalender freigegeben ist."]),
        ("Songtexte", "2026-12-25", "25. Dezember 2026", ["Lyrics-Widget: im Dock die gesungene Zeile, auf dem Schreibtisch der ganze Text.", "Claude Limits zeigen nur noch echte Zahlen, mit Anmeldung im Widget.", "Musik und Spotify folgen der Lautstärke schon beim Ziehen.", "Braucht weniger Speicher und Rechenzeit."]),
        ("3D-Widgets und Lautstärke", "2026-12-22", "22. Dezember 2026", ["Plattenspieler, Tiere und Equalizer als 3D-Modelle.", "Neun neue Stile und Farbverläufe für die Lautstärke.", "Looks für alles gelten auch im Dock."]),
        ("Pearl und Abalone", "2026-12-21", "21. Dezember 2026", ["Zwei Themes in Perlmutt.", "App-Icons, Uhr und Skulpturen in echtem 3D.", "Bewegungen der 3D-Icons wählbar."]),
        ("Uhr und Ambience", "2026-12-16", "16. Dezember 2026", ["Ambience auf dem Schreibtisch: Staub, Schnee, Glut, Glühwürmchen, Wellen und Fische.", "Texturen in den Ziffern der Uhr, weiche Kanten, Licht und Schatten.", "Apps nach oben aus dem Dock ziehen entfernt sie.", "Das Studio im Apple-Design."]),
        ("Liquid Glass", "2026-12-15", "15. Dezember 2026", ["Das Theme Vitrine mit echtem Liquid Glass.", "Widgets auf dem Raster des iPhone, Equalizer mit neuen Visualizern.", "Der Schreibtisch passt auf kleinere Bildschirme."]),
        ("Claude, Tiere und Plattenspieler", "2026-12-14", "14. Dezember 2026", ["Claude Limits über die Statuszeile von Claude Code.", "Ein Gehege mit Tieren und eine Pixelkatze auf dem Dock.", "Plattenspieler, neue Themes, Lautstärke pro App."]),
        ("tact Dock", "2026-12-11", "11. Dezember 2026", ["Ein eigenes Dock mit Apps, Widgets und Papierkorb.", "Fenster rasten über dem Dock ein.", "Widgets für Krypto, Claude Limits, Ungelesenes und Equalizer."])],
}
D = {
 "en": dict(title="Download – tact.my", desc=f"tact {VERSION} for macOS 14 and later. Real Liquid Glass on macOS 26.", head="Download",
            meta=f"Version {VERSION} · macOS 14 and later · Apple Silicon", btn="Download for Mac", src="Source code",
            build="# build and run", gh="View on GitHub", first="First launch",
            perm=["<b>Open Anyway</b> in System Settings, Privacy &amp; Security", "<b>Accessibility</b> for snapping windows", "<b>Calendar</b> for the next event", "<b>Automation</b> for Music and Spotify"], log="Versions"),
 "de": dict(title="Download – tact.my", desc=f"tact {VERSION} für macOS 14 und neuer. Auf macOS 26 mit echtem Liquid Glass.", head="Download",
            meta=f"Version {VERSION} · macOS 14 und neuer · Apple Silicon", btn="Für Mac laden", src="Quellcode",
            build="# bauen und starten", gh="Auf GitHub ansehen", first="Beim ersten Start",
            perm=["<b>Dennoch öffnen</b> in Systemeinstellungen, Datenschutz &amp; Sicherheit", "<b>Bedienungshilfen</b> für eingerastete Fenster", "<b>Kalender</b> für den nächsten Termin", "<b>Automation</b> für Music und Spotify"], log="Versionen"),
}


def download(lang):
    d = D[lang]
    log = "".join(f"""
      <section>
        <div><h3>{t}</h3><time datetime="{iso}">{when}</time></div>
        <ul>{''.join(f'<li>{i}</li>' for i in items)}</ul>
      </section>""" for t, iso, when, items in LOG[lang])
    page(lang, "download.html", d["title"], d["desc"], f"""
  <header class="kapitel zeile kopf">
    <h1>{d['head']}</h1>
    <div class="laden"><a class="btn" href="https://github.com/philnotx-web/tact/releases/latest">{d['btn']}</a><p>{d['meta']}</p></div>
  </header>
  <section class="kapitel zeile">
    <h2>{d['first']}</h2>
    <ul class="liste">{"".join(f"<li>{p}</li>" for p in d["perm"])}</ul>
  </section>
  <section class="kapitel zeile" id="source">
    <h2>{d['src']}</h2>
    <div><pre><span class="c">{d['build']}</span>
git clone https://github.com/philnotx-web/tact
cd tact && ./build.sh --run</pre>
      <p><a href="https://github.com/philnotx-web/tact">{d['gh']}</a></p></div>
  </section>
  <section class="kapitel zeile" id="versions">
    <h2>{d['log']}</h2>
    <div class="log">{log}
    </div>
  </section>""")


# ---------- Kontakt ----------

C = {
 "en": dict(title="Contact – tact.my", head="Contact", desc="Questions, bugs or ideas about tact.", web="Website",
            note="tact.my sets no cookies, loads nothing from other servers and counts no visits. Only your chosen colours are kept, in your own browser.", privacy="Privacy"),
 "de": dict(title="Kontakt – tact.my", head="Kontakt", desc="Fragen, Fehler oder Ideen zu tact.", web="Website",
            note="tact.my setzt keine Cookies, lädt nichts von fremden Servern und zählt keine Besuche. Nur die gewählte Farbwelt bleibt in deinem Browser.", privacy="Datenschutz"),
}


def contact(lang):
    c = C[lang]
    page(lang, "contact.html", c["title"], c["desc"], f"""
  <header class="kapitel zeile kopf">
    <h1>{c['head']}</h1>
    <div class="kontakt">
      <a href="https://discord.com/users/ph1lv"><span>Discord</span><b>ph1lv</b></a>
      <a href="https://stole.cc"><span>{c['web']}</span><b>stole.cc</b></a>
    </div>
  </header>
  <section class="kapitel zeile" id="privacy">
    <h2>{c['privacy']}</h2>
    <p class="lauftext">{c['note']}</p>
  </section>""")


for lang in ("en", "de"):
    landing(lang)
    features(lang)
    download(lang)
    contact(lang)

# Alte deutsche Dateinamen leiten weiter
for old, new in (("funktionen.html", "/de/features"), ("impressum.html", "/de/contact")):
    with open(os.path.join(SITE, old), "w") as f:
        f.write(f'<!DOCTYPE html><meta charset="utf-8"><meta http-equiv="refresh" content="0; url={new}"><title>tact.my</title><a href="{new}">tact.my</a>\n')
print("8 Seiten")
