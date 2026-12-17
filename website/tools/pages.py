#!/usr/bin/env python3
"""Baut die Seiten auf Englisch (oben) und Deutsch (Ordner de/) aus einem Rahmen.

    python3 tools/pages.py
"""
import os

HERE = os.path.dirname(os.path.abspath(__file__))
SITE = os.path.dirname(HERE)

LOGO = ('<svg viewBox="0 0 32 32" aria-hidden="true"><rect x="2.25" y="2.25" width="27.5" height="27.5" rx="8" fill="#f4f4f7" stroke="#000" stroke-opacity=".16" stroke-width=".5"/>'
        '<circle cx="18.2" cy="14.6" r="4.4" fill="#1d1d22"/><rect x="7.6" y="20.4" width="16.4" height="3.2" rx="1.6" fill="#1d1d22"/></svg>')

# Die Wortmarke: „tact“ klein, mit dem Punkt und dem Strich aus dem App-Symbol.
# Der Punkt steht auf der Grundlinie, der Strich liegt darunter (siehe .wm in style.css).
WM = '<span class="wm"><span class="wm__w">tact<i></i></span></span>'

# Das echte App-Symbol (aus Support/AppIcon.png verkleinert)
ICON = '<img class="appicon in" src="media/icon.png" width="128" height="128" alt="">'

SITE_URL = "https://tact.my/"

UI = {
    "en": dict(features="Features", versions="Versions", contact="Contact", get="Download", skip="Skip to content",
               colour="Colours", close="Close", prev="Previous", next="Next",
               download="Download", privacy="Privacy"),
    "de": dict(features="Funktionen", versions="Versionen", contact="Kontakt", get="Laden", skip="Zum Inhalt",
               colour="Farbwelt", close="Schließen", prev="Zurück", next="Weiter",
               download="Download", privacy="Datenschutz"),
}

PAGES = ["index.html", "features.html", "download.html", "contact.html"]


def page(lang, file, title, description, body, current=None):
    u = UI[lang]
    up = "" if lang == "en" else "../"          # Pfad zu den gemeinsamen Dateien
    other = "de/" + file if lang == "en" else "../" + file

    def nav(href, label, key, cls="nav__link"):
        cur = ' aria-current="page"' if key == current else ""
        return f'<a class="{cls}" href="{href}"{cur}>{label}</a>'

    en_href = file if lang == "en" else other
    de_href = other if lang == "en" else file
    def full(lng):
        path = ("" if lng == "en" else "de/") + ("" if file == "index.html" else file)
        return SITE_URL + path
    url = full(lang)
    other_url = full("de" if lang == "en" else "en")
    html = f"""<!DOCTYPE html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<meta name="claude:search" content="Preview of tact.my, the website for tact, a macOS app for the Dock, desktop and windows. Soft colour gradients in six colour worlds (white or dark), glass panels, real recordings of the app, a before and after slider and a download button.">
<meta name="description" content="{description}">
<meta name="color-scheme" content="dark light">
<link rel="canonical" href="{url}">
<link rel="alternate" hreflang="{'de' if lang == 'en' else 'en'}" href="{other_url}">
<link rel="icon" href="{up}media/icon.svg" type="image/svg+xml">
<link rel="apple-touch-icon" href="{up}media/icon-180.png">
<meta property="og:site_name" content="tact.my">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{description}">
<meta property="og:url" content="{url}">
<meta property="og:image" content="{SITE_URL}media/reel.jpg">
<script>(function(r){{r.classList.add("js");try{{var t=localStorage.getItem("tact-theme");if(!t&&matchMedia("(prefers-color-scheme: light)").matches)t="weiss";if(t&&t!=="glut")r.dataset.theme=t}}catch(e){{}}}})(document.documentElement)</script>
<link rel="stylesheet" href="{up}style.css">
<script src="{up}site.js" defer></script>
</head>
<body>
<a class="skip" href="#main">{u['skip']}</a>
<div class="aura" aria-hidden="true"><i></i><i></i><i></i><i></i></div>

<header class="nav">
  <nav class="nav__bar glass" aria-label="tact.my">
    <a class="nav__brand logo" href="index.html" aria-label="tact.my">{LOGO}{WM}</a>
    {nav("features.html", u['features'], "features")}
    {nav("download.html#versions", u['versions'], "versions", "nav__link hide-s")}
    {nav("contact.html", u['contact'], "contact", "nav__link hide-s")}
    <div class="swatches" role="group" aria-label="{u['colour']}"></div>
    <div class="lang" role="group" aria-label="Language">
      <a href="{en_href}" hreflang="en" lang="en" aria-current="{str(lang == 'en').lower()}">EN</a>
      <a href="{de_href}" hreflang="de" lang="de" aria-current="{str(lang == 'de').lower()}">DE</a>
    </div>
    <a class="btn btn--small" href="download.html">{u['get']}</a>
  </nav>
</header>

<main id="main">
{body.replace('src="media/', f'src="{up}media/').replace('poster="media/', f'poster="{up}media/').replace('data-full="media/', f'data-full="{up}media/')}
</main>

<footer class="foot">
  <div class="wrap foot__row">
    <a class="foot__brand logo" href="index.html">{LOGO}<span>tact.my</span></a>
    <a href="features.html">{u['features']}</a>
    <a href="download.html">{u['download']}</a>
    <a href="download.html#versions">{u['versions']}</a>
    <a href="contact.html">{u['contact']}</a>
    <div class="swatches swatches--foot" role="group" aria-label="{u['colour']}"></div>
  </div>
</footer>

<div class="lightbox" role="dialog" aria-modal="true" aria-label="tact.my" hidden>
  <div class="lightbox__bar"><span class="logo">{LOGO}{WM}</span><button class="lightbox__close" type="button">{u['close']}</button></div>
  <div class="lightbox__stage"></div>
</div>
</body>
</html>
"""
    folder = SITE if lang == "en" else os.path.join(SITE, "de")
    os.makedirs(folder, exist_ok=True)
    with open(os.path.join(folder, file), "w") as f:
        f.write(html)


def video(name, label, restart=True, preload="none", zoom=True):
    r = " data-restart" if restart else ""
    z = " data-zoom" if zoom else ""
    return (f'<video data-auto{r}{z} muted loop playsinline preload="{preload}" poster="media/{name}.jpg" '
            f'aria-label="{label}"><source src="media/{name}.mp4" type="video/mp4"></video>')


def img(name, alt, lazy=True):
    extra = ' loading="lazy"' if lazy else ""
    return f'<img src="media/{name}.jpg" alt="{alt}" data-zoom{extra}>'


def points(items):
    return '<ul class="points in">' + "".join(f"<li>{i}</li>" for i in items) + "</ul>"


def split(id, title, lede, items, media, flip=False):
    cls = "split" + (" split--flip" if flip else "")
    return f"""
  <section class="band" id="{id}" aria-labelledby="{id}-h" data-reveal>
    <div class="wrap {cls}">
      <div class="split__text">
        <h2 class="headline in" id="{id}-h">{title}</h2>
        <p class="lede in">{lede}</p>
        {points(items)}
      </div>
      <div class="media glass in">{media}</div>
    </div>
  </section>"""


def centered(id, title, lede, media):
    return f"""
  <section class="band" id="{id}" aria-labelledby="{id}-h" data-reveal>
    <div class="wrap">
      <div class="center head"><h2 class="headline in" id="{id}-h">{title}</h2><p class="lede in">{lede}</p></div>
      <div class="media glass wide in">{media}</div>
    </div>
  </section>"""


# ---------- Texte ----------

T = {
 "en": dict(
  title="tact.my – your Mac, the way you want it",
  desc="tact is a macOS app that reworks the Dock, desktop and windows: its own Dock, widgets, themes and a Studio to set it all up.",
  pitch="A macOS app that makes your <b>Dock, desktop and windows</b> the way you always wanted them.",
  get="Download for Mac", watch="Take a look",
  reel="A short showcase of tact: desktop, Dock, cards, Studio and themes.",
  facts_l="At a glance", facts=[("Its own Dock", "Apps, music and widgets on glass"), ("19 looks", "From macOS to Liquid Glass"),
         ("Desktop widgets", "Clock, music, Claude, pets"), ("No account", "No tracking, nothing to sign up for")],
  cmp_t="Before and after.", cmp_l="Drag across to compare the macOS Dock with tact.", cmp_a="macOS", cmp_b="tact",
  cmp_alt_a="The desktop with the standard macOS Dock.", cmp_alt_b="The same desktop with tact: its own Dock, widgets and a big clock.",
  dock_t="Your Dock.", dock_l="A bar that magnifies, shows what's playing and keeps your widgets close.",
  dock_p=["<b>Sort</b> apps and widgets by dragging", "<b>Badges</b> from Mail, Discord and WhatsApp", "<b>Right-click</b> for folders and windows", "The system Dock steps aside"],
  dock_v="The tact Dock slides in, apps magnify under the pointer, widgets show their controls.",
  looks_t="Every look.", looks_l="Glass, paper, metal, neon. One click and the whole Dock changes.",
  looks_v="The Dock goes through all of its themes.",
  cards_t="One click, everything there.", cards_l="Every widget opens a card above the Dock.",
  cards_p=["<b>Claude limits</b> for five hours and the week", "<b>Crypto</b> prices with a chart", "<b>Music</b> from Apple Music, Spotify or the browser", "<b>Volume</b> by dragging the tile"],
  cards_v="Claude limits, crypto prices and Now Playing open their cards, then the volume is dragged.",
  studio_t="Set up in the Studio.", studio_l="Laid out like System Settings. Every change shows up live on your screen.",
  shots=[("s-desktop", "Desktop"), ("s-look", "Look"), ("s-dock", "Dock"), ("s-ambience", "Ambience"),
         ("s-gadgets", "Gadgets"), ("s-wallpaper", "Wallpaper"), ("s-menubar", "Menu bar"), ("s-settings", "Settings")],
  shot_alt="The {} page of the tact Studio.",
  desk_t="Your desktop, lived in.", desk_l="Widgets behind your windows, on the same grid as the iPhone.",
  desk_p=["Clock, music, Claude, calendar, battery", "A pixel cat in its little garden", "<b>Ambience</b>: dust, snow, embers, fireflies, fish"],
  desk_v="Desktop widgets, then fireflies drifting over the wallpaper.",
  motion_t="In motion.", motion_l="Slide, bounce, pop, float or fade. Pick how the Dock appears.",
  motion_v="The Dock leaves and comes back with five different animations.",
  more_t="And more.",
  extras=[("x-claude", "Claude limits", "Straight from Claude Code."), ("x-crypto", "Crypto", "BTC, ETH, SOL, XRP and DOGE."),
          ("x-music", "Music", "Cover, title and player in one click."), ("x-volume", "Volume", "Drag right on the Dock."),
          ("x-widgets", "Widgets", "A tidy column on the desktop."), ("x-pets", "Pets", "A cat lives on your desktop."),
          ("x-ambience", "Ambience", "Something alive over your wallpaper."), ("x-wallpapers", "Wallpapers", "Change them without leaving tact.")],
  get_t="Get " + WM, get_l="For macOS 14 and later. No account, no tracking. Always at tact.my.", log="Version history", src="Source code", all="All features",
 ),
 "de": dict(
  title="tact.my – dein Mac, wie du ihn willst",
  desc="tact ist eine App für macOS, die Dock, Schreibtisch und Fenster neu macht: ein eigenes Dock, Widgets, Themes und ein Studio für alles.",
  pitch="Eine App für macOS, die <b>Dock, Schreibtisch und Fenster</b> so macht, wie du sie immer haben wolltest.",
  get="Für Mac laden", watch="Ansehen",
  reel="Ein kurzer Überblick: Schreibtisch, Dock, Karten, Studio und Themes.",
  facts_l="Auf einen Blick", facts=[("Eigenes Dock", "Apps, Musik und Widgets auf Glas"), ("19 Looks", "Von macOS bis Liquid Glass"),
         ("Widgets", "Uhr, Musik, Claude, Tiere"), ("Kein Konto", "Kein Tracking, keine Anmeldung")],
  cmp_t="Vorher, nachher.", cmp_l="Zieh rüber und vergleiche das macOS-Dock mit tact.", cmp_a="macOS", cmp_b="tact",
  cmp_alt_a="Der Schreibtisch mit dem normalen macOS-Dock.", cmp_alt_b="Derselbe Schreibtisch mit tact: eigenes Dock, Widgets und große Uhr.",
  dock_t="Dein Dock.", dock_l="Eine Leiste, die vergrößert, zeigt, was läuft, und deine Widgets dabeihat.",
  dock_p=["<b>Sortieren</b> per Ziehen", "<b>Badges</b> von Mail, Discord und WhatsApp", "<b>Rechtsklick</b> für Ordner und Fenster", "Das System-Dock tritt zur Seite"],
  dock_v="Das tact Dock fährt herein, Apps wachsen unter dem Zeiger, Widgets zeigen ihre Knöpfe.",
  looks_t="Jeder Look.", looks_l="Glas, Papier, Metall, Neon. Ein Klick, und das ganze Dock wechselt.",
  looks_v="Das Dock wechselt durch alle Themes.",
  cards_t="Ein Klick, alles da.", cards_l="Jedes Widget klappt eine Karte über dem Dock auf.",
  cards_p=["<b>Claude Limits</b> für fünf Stunden und die Woche", "<b>Krypto</b>-Kurse mit Verlauf", "<b>Musik</b> aus Apple Music, Spotify oder dem Browser", "<b>Lautstärke</b> durch Ziehen"],
  cards_v="Claude Limits, Krypto-Kurse und Now Playing öffnen ihre Karten, dann wird die Lautstärke gezogen.",
  studio_t="Eingestellt im Studio.", studio_l="Aufgebaut wie die Systemeinstellungen. Jede Änderung siehst du sofort.",
  shots=[("s-desktop", "Desktop"), ("s-look", "Look"), ("s-dock", "Dock"), ("s-ambience", "Ambience"),
         ("s-gadgets", "Gadgets"), ("s-wallpaper", "Hintergrund"), ("s-menubar", "Menüleiste"), ("s-settings", "Einstellungen")],
  shot_alt="Die Seite {} im Studio von tact.",
  desk_t="Dein Schreibtisch, bewohnt.", desk_l="Widgets hinter deinen Fenstern, auf dem Raster des iPhone.",
  desk_p=["Uhr, Musik, Claude, Kalender, Akku", "Eine Pixelkatze in ihrem Gehege", "<b>Ambience</b>: Staub, Schnee, Glut, Glühwürmchen, Fische"],
  desk_v="Schreibtisch-Widgets, dann Glühwürmchen über dem Hintergrund.",
  motion_t="In Bewegung.", motion_l="Gleiten, Federn, Aufploppen, Schweben oder Einblenden. Du wählst, wie das Dock erscheint.",
  motion_v="Das Dock geht und kommt mit fünf verschiedenen Animationen.",
  more_t="Und noch mehr.",
  extras=[("x-claude", "Claude Limits", "Direkt aus Claude Code."), ("x-crypto", "Krypto", "BTC, ETH, SOL, XRP und DOGE."),
          ("x-music", "Musik", "Cover, Titel und Player mit einem Klick."), ("x-volume", "Lautstärke", "Einfach am Dock ziehen."),
          ("x-widgets", "Widgets", "Eine ordentliche Spalte auf dem Schreibtisch."), ("x-pets", "Tiere", "Eine Katze wohnt auf deinem Schreibtisch."),
          ("x-ambience", "Ambience", "Etwas Leben über dem Hintergrund."), ("x-wallpapers", "Hintergründe", "Wechseln, ohne tact zu verlassen.")],
  get_t="Hol dir " + WM, get_l="Für macOS 14 und neuer. Ohne Konto, ohne Tracking. Immer auf tact.my.", log="Versionsverlauf", src="Quellcode", all="Alle Funktionen",
 ),
}


def landing(lang):
    t = T[lang]
    u = UI[lang]
    facts = "".join(f'<div class="fact glass in"><b>{a}</b><span>{b}</span></div>' for a, b in t["facts"])
    def shot_cls(i):
        return " g--big" if i == 0 else (" g--third" if i >= 5 else "")
    gallery = "".join(f'<figure class="glass in{shot_cls(i)}">{img(n, t["shot_alt"].format(c))}<figcaption>{c}</figcaption></figure>' for i, (n, c) in enumerate(t["shots"]))
    cards = "\n".join(f"""      <article class="card glass">
        {img(n, a)}
        <div><p class="title">{a}</p><p>{b}</p></div>
      </article>""" for n, a, b in t["extras"])
    body = f"""
  <section class="hero" aria-label="tact" data-reveal>
    <div class="wrap">
      {ICON}
      <h1 class="display in">{WM}</h1>
      <p class="lede in">{t['pitch']}</p>
      <div class="btns in">
        <a class="btn" href="download.html">{t['get']} <small>0.1.0</small></a>
        <a class="btn btn--glass" href="#compare">{t['watch']}</a>
      </div>
    </div>
    <div class="hero__screen glass in">{video("reel", t['reel'], restart=False, preload="auto")}</div>
  </section>

  <section class="band--tight" aria-label="{t['facts_l']}" data-reveal>
    <div class="wrap facts">{facts}</div>
  </section>

  <section class="band" id="compare" aria-labelledby="compare-h" data-reveal>
    <div class="wrap">
      <div class="center head"><h2 class="headline in" id="compare-h">{t['cmp_t']}</h2><p class="lede in">{t['cmp_l']}</p></div>
      <div class="compare glass wide in">
        <div class="compare__box">
          <img src="media/compare-macos.jpg" alt="{t['cmp_alt_a']}" loading="lazy">
          <img class="after" src="media/compare-tact.jpg" alt="{t['cmp_alt_b']}" loading="lazy">
          <span class="compare__line"><span class="compare__knob"></span></span>
          <span class="compare__tag compare__tag--l">{t['cmp_a']}</span><span class="compare__tag compare__tag--r">{t['cmp_b']}</span>
          <input type="range" min="0" max="100" value="50" aria-label="{t['cmp_a']} / {t['cmp_b']}">
        </div>
      </div>
    </div>
  </section>
{split("dock", t['dock_t'], t['dock_l'], t['dock_p'], video("dock-calm", t['dock_v']))}
{centered("looks", t['looks_t'], t['looks_l'], video("looks-calm", t['looks_v']))}
{split("cards", t['cards_t'], t['cards_l'], t['cards_p'], video("cards-calm", t['cards_v']), flip=True)}

  <section class="band" id="studio" aria-labelledby="studio-h" data-reveal>
    <div class="wrap">
      <div class="center head"><h2 class="headline in" id="studio-h">{t['studio_t']}</h2><p class="lede in">{t['studio_l']}</p></div>
      <div class="gallery">{gallery}</div>
    </div>
  </section>
{split("desk", t['desk_t'], t['desk_l'], t['desk_p'], video("desk", t['desk_v']))}
{centered("motion", t['motion_t'], t['motion_l'], video("motion-calm", t['motion_v']))}

  <section class="extras" aria-labelledby="extras-h" data-reveal>
    <div class="wrap extras__head">
      <h2 class="headline in" id="extras-h">{t['more_t']}</h2>
      <div class="extras__nav in">
        <button class="glass" type="button" data-rail="prev" aria-label="{u['prev']}"></button>
        <button class="glass" type="button" data-rail="next" aria-label="{u['next']}"></button>
      </div>
    </div>
    <div class="rail">
{cards}
    </div>
  </section>

  <section class="get" aria-labelledby="get-h" data-reveal>
    <div class="wrap">
      <div class="get__box glass">
        {ICON.replace('class="appicon in"', 'class="appicon appicon--s in"')}
        <h2 class="display in" id="get-h">{t['get_t']}</h2>
        <p class="lede in">{t['get_l']}</p>
        <div class="btns in"><a class="btn" href="download.html">{t['get']} <small>0.1.0</small></a></div>
        <div class="get__links in">
          <a class="btn btn--glass btn--small" href="download.html#versions">{t['log']}</a>
          <a class="btn btn--glass btn--small" href="download.html#source">{t['src']}</a>
          <a class="btn btn--glass btn--small" href="features.html">{t['all']}</a>
        </div>
      </div>
    </div>
  </section>"""
    page(lang, "index.html", t["title"], t["desc"], body)


# ---------- Features ----------

F = {
 "en": dict(title="Features – tact.my", head="Features", lede="Everything tact does today, in peace and quiet.", get="Download for Mac",
  groups=[
   ("dock-calm", "Dock", "Your apps, running programs, widgets and the bin.", ["Sort by dragging", "Badges from Mail, Discord, WhatsApp", "Right-click for folders and windows", "The system Dock steps aside"]),
   ("looks-calm", "Looks", "19 themes, or a look of your own for the Dock, desktop and menu bar.", ["Liquid Glass, vibrancy, paper, metal", "Tint, corners, borders, font", "Save and share your own looks"]),
   ("cards-calm", "Cards", "Click a widget and its card opens above the Dock.", ["Claude limits: five hours and the week", "Crypto: BTC, ETH, SOL, XRP, DOGE", "Music: Apple Music, Spotify, browser video", "Volume: drag the tile"]),
   ("desk-calm", "Desktop", "Widgets behind your windows, on the iPhone grid.", ["Clock, music, Claude, event, battery, note", "Pets and a turntable", "Ambience: dust, snow, embers, fireflies, waves, fish"]),
   ("motion-calm", "Motion", "How the Dock appears and how apps leave it.", ["Slide, bounce, pop, float, fade", "Dissolve, sink or fade when an app quits"]),
   ("windows-calm", "Windows", "Windows snap into place and always end above the Dock.", ["⌘1 left, ⌘2 right, ⌘0 full", "⌘H hides only the Studio"]),
   ("studio-calm", "Studio", "Everything in one window, live on your screen.", ["Dock, desktop, menu bar, ambience, gadgets", "Look, wallpaper, settings", "Scenes like Work, Evening and Present"]),
  ],
  keys="Shortcuts", keys_l="<kbd>⌃⌥⌘T</kbd> show or hide everything · <kbd>⌃⌥⌘E</kbd> Studio · <kbd>⌃⌥⌘S</kbd> next scene · <kbd>⌃⌥⌘ Space</kbd> play/pause"),
 "de": dict(title="Funktionen – tact.my", head="Funktionen", lede="Alles, was tact heute kann, in Ruhe angesehen.", get="Für Mac laden",
  groups=[
   ("dock-calm", "Dock", "Deine Apps, laufende Programme, Widgets und der Papierkorb.", ["Sortieren per Ziehen", "Badges von Mail, Discord, WhatsApp", "Rechtsklick für Ordner und Fenster", "Das System-Dock tritt zur Seite"]),
   ("looks-calm", "Looks", "19 Themes oder ein eigener Look für Dock, Schreibtisch und Menüleiste.", ["Liquid Glass, Vibrancy, Papier, Metall", "Tönung, Ecken, Rahmen, Schrift", "Eigene Looks speichern und teilen"]),
   ("cards-calm", "Karten", "Ein Klick auf ein Widget öffnet seine Karte über dem Dock.", ["Claude Limits: fünf Stunden und Woche", "Krypto: BTC, ETH, SOL, XRP, DOGE", "Musik: Apple Music, Spotify, Videos im Browser", "Lautstärke: an der Kachel ziehen"]),
   ("desk-calm", "Schreibtisch", "Widgets hinter deinen Fenstern, auf dem Raster des iPhone.", ["Uhr, Musik, Claude, Termin, Akku, Notiz", "Tiere und ein Plattenspieler", "Ambience: Staub, Schnee, Glut, Glühwürmchen, Wellen, Fische"]),
   ("motion-calm", "Bewegung", "Wie das Dock erscheint und wie Apps es verlassen.", ["Gleiten, Federn, Aufploppen, Schweben, Einblenden", "Auflösen, Sinken, Verblassen beim Beenden"]),
   ("windows-calm", "Fenster", "Fenster rasten ein und enden immer über dem Dock.", ["⌘1 links, ⌘2 rechts, ⌘0 ganz", "⌘H blendet nur das Studio aus"]),
   ("studio-calm", "Studio", "Alles in einem Fenster, live auf deinem Bildschirm.", ["Dock, Desktop, Menüleiste, Ambience, Gadgets", "Look, Hintergrund, Einstellungen", "Szenen wie Work, Evening und Present"]),
  ],
  keys="Kurzbefehle", keys_l="<kbd>⌃⌥⌘T</kbd> alles ein- und ausblenden · <kbd>⌃⌥⌘E</kbd> Studio · <kbd>⌃⌥⌘S</kbd> nächste Szene · <kbd>⌃⌥⌘ Leertaste</kbd> Play/Pause"),
}


def features(lang):
    f = F[lang]
    blocks = []
    for i, (name, title, text, items) in enumerate(f["groups"]):
        cls = "feature glass in" + (" feature--flip" if i % 2 else "")
        lis = "".join(f"<li>{x}</li>" for x in items)
        blocks.append(f"""
    <article class="{cls}" id="{name.split('-')[0]}" data-reveal>
      {video(name, title)}
      <div class="feature__text"><h2 class="title">{title}</h2><p>{text}</p><ul>{lis}</ul></div>
    </article>""")
    body = f"""
  <section class="wrap page-head" data-reveal>
    <h1 class="display in">{f['head']}</h1>
    <p class="lede in">{f['lede']}</p>
    <div class="btns in"><a class="btn" href="download.html">{f['get']}</a></div>
  </section>
  <section class="wrap">{''.join(blocks)}
  </section>
  <section class="wrap band--tight" data-reveal style="padding-bottom:120px">
    <div class="glass tile in center"><p class="title">{f['keys']}</p><p>{f['keys_l']}</p></div>
  </section>"""
    page(lang, "features.html", f["title"], f["lede"], body, current="features")


# ---------- Download ----------

LOG = {
 "en": [("Clock and ambience", "2026-12-16", "16 December 2026", ["Ambience on the desktop: dust, snow, embers, fireflies, waves and fish.", "Textures in the clock's digits, soft edges, light and shade.", "Drag an app up out of the Dock to remove it.", "The Studio in the Apple design."]),
        ("Liquid Glass", "2026-12-15", "15 December 2026", ["The Vitrine theme with real Liquid Glass.", "Widgets on the iPhone grid, an equalizer with new visualizers.", "The desktop fits smaller screens."]),
        ("Claude, pets and a turntable", "2026-12-14", "14 December 2026", ["Claude limits through Claude Code's status line.", "A garden with pets and a pixel cat on the Dock.", "Turntable, new themes, volume per app."]),
        ("tact Dock", "2026-12-11", "11 December 2026", ["Its own Dock with apps, widgets and the bin.", "Windows snap into place above the Dock.", "Widgets for crypto, Claude limits, unread and an equalizer."])],
 "de": [("Uhr und Ambience", "2026-12-16", "16. Dezember 2026", ["Ambience auf dem Schreibtisch: Staub, Schnee, Glut, Glühwürmchen, Wellen und Fische.", "Texturen in den Ziffern der Uhr, weiche Kanten, Licht und Schatten.", "Apps nach oben aus dem Dock ziehen entfernt sie.", "Das Studio im Apple-Design."]),
        ("Liquid Glass", "2026-12-15", "15. Dezember 2026", ["Das Theme Vitrine mit echtem Liquid Glass.", "Widgets auf dem Raster des iPhone, Equalizer mit neuen Visualizern.", "Der Schreibtisch passt auf kleinere Bildschirme."]),
        ("Claude, Tiere und Plattenspieler", "2026-12-14", "14. Dezember 2026", ["Claude Limits über die Statuszeile von Claude Code.", "Ein Gehege mit Tieren und eine Pixelkatze auf dem Dock.", "Plattenspieler, neue Themes, Lautstärke pro App."]),
        ("tact Dock", "2026-12-11", "11. Dezember 2026", ["Ein eigenes Dock mit Apps, Widgets und Papierkorb.", "Fenster rasten über dem Dock ein.", "Widgets für Krypto, Claude Limits, Ungelesenes und Equalizer."])],
}
D = {
 "en": dict(title="Download – tact.my", head="Get " + WM, lede="Version 0.1.0 for macOS 14 and later. Real Liquid Glass on macOS 26.",
            meta="Disk image · Apple Silicon · 16 December 2026", btn="Download", src="Source code", src_l="Swift, SwiftUI and AppKit. Built with one command.",
            build="# build and run", gh="View on GitHub", first="First launch", first_l="macOS only asks for what you turn on.",
            perm=["<b>Accessibility</b> for snapping windows", "<b>Calendar</b> for the next event", "<b>Automation</b> for Music and Spotify"], log="Version history"),
 "de": dict(title="Download – tact.my", head="Hol dir " + WM, lede="Version 0.1.0 für macOS 14 und neuer. Auf macOS 26 mit echtem Liquid Glass.",
            meta="Disk-Image · Apple Silicon · 16. Dezember 2026", btn="Herunterladen", src="Quellcode", src_l="Swift, SwiftUI und AppKit. Gebaut mit einem Befehl.",
            build="# bauen und starten", gh="Auf GitHub ansehen", first="Beim ersten Start", first_l="macOS fragt nur nach dem, was du einschaltest.",
            perm=["<b>Bedienungshilfen</b> für eingerastete Fenster", "<b>Kalender</b> für den nächsten Termin", "<b>Automation</b> für Music und Spotify"], log="Versionsverlauf"),
}


def download(lang):
    d = D[lang]
    log = "\n".join(f"""      <section>
        <div><h3>{t}</h3><time datetime="{iso}">{when}</time></div>
        <ul>{''.join(f'<li>{i}</li>' for i in items)}</ul>
      </section>""" for t, iso, when, items in LOG[lang])
    perm = "".join(f"<li>{p}</li>" for p in d["perm"])
    body = f"""
  <section class="wrap page-head" data-reveal>
    <h1 class="display in">{d['head']}</h1>
    <p class="lede in">{d['lede']}</p>
  </section>
  <section class="wrap dl" data-reveal>
    <div class="glass tile tile--wide in">
      <div class="dl__name">{ICON.replace('class="appicon in"', 'class="appicon appicon--xs"')}<div><p class="headline" style="font-size:clamp(34px,4vw,52px)">{WM} 0.1.0</p><p class="meta">{d['meta']}</p></div></div>
      <a class="btn" href="https://github.com/philnotx-web/tact/releases/latest">{d['btn']}</a>
    </div>
    <div class="glass tile in" id="source">
      <p class="title">{d['src']}</p>
      <p>{d['src_l']}</p>
      <pre><span class="c">{d['build']}</span>
git clone https://github.com/philnotx-web/tact
cd tact && ./build.sh --run</pre>
      <a class="btn btn--glass" href="https://github.com/philnotx-web/tact">{d['gh']}</a>
    </div>
    <div class="glass tile in">
      <p class="title">{d['first']}</p>
      <p>{d['first_l']}</p>
      <ul class="perm">{perm}</ul>
    </div>
  </section>
  <section class="wrap band--tight" id="versions" data-reveal style="padding-bottom:120px">
    <h2 class="headline center in" style="margin:40px 0 30px">{d['log']}</h2>
    <div class="glass log in">
{log}
    </div>
  </section>"""
    page(lang, "download.html", d["title"], d["lede"], body, current="versions")


# ---------- Kontakt ----------

C = {
 "en": dict(title="Contact – tact.my", head="Contact", lede="Questions, bugs or ideas? Write on Discord.", dc="Message ph1lv", web="Everything else",
            note="tact.my sets no cookies, loads nothing from other servers and counts no visits. Only your chosen colours are kept, in your own browser."),
 "de": dict(title="Kontakt – tact.my", head="Kontakt", lede="Fragen, Fehler oder Ideen? Schreib einfach auf Discord.", dc="Schreib ph1lv an", web="Alles andere",
            note="tact.my setzt keine Cookies, lädt nichts von fremden Servern und zählt keine Besuche. Nur die gewählte Farbwelt bleibt in deinem Browser."),
}


def contact(lang):
    c = C[lang]
    body = f"""
  <section class="wrap page-head" data-reveal>
    <h1 class="display in">{c['head']}</h1>
    <p class="lede in">{c['lede']}</p>
  </section>
  <section class="wrap" data-reveal>
    <div class="contact">
      <a class="glass in" href="https://discord.com/users/ph1lv"><b>Discord</b><span>ph1lv · {c['dc']}</span></a>
      <a class="glass in" href="https://stole.cc"><b>stole.cc</b><span>{c['web']}</span></a>
    </div>
    <p class="small-print in" id="privacy">{c['note']}</p>
  </section>"""
    page(lang, "contact.html", c["title"], c["lede"], body, current="contact")


for lang in ("en", "de"):
    landing(lang)
    features(lang)
    download(lang)
    contact(lang)

# Alte deutsche Dateinamen leiten weiter
for old, new in (("funktionen.html", "de/features.html"), ("impressum.html", "de/contact.html")):
    with open(os.path.join(SITE, old), "w") as f:
        f.write(f'<!DOCTYPE html><meta charset="utf-8"><meta http-equiv="refresh" content="0; url={new}"><title>tact.my</title><a href="{new}">tact.my</a>\n')
print("8 Seiten")
