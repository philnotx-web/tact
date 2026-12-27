#!/usr/bin/env python3
"""Baut die Seiten auf Englisch (oben) und Deutsch (Ordner de/) aus einem Rahmen.

    python3 tools/pages.py
"""
import json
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
<meta name="claude:search" content="Preview of tact.my, the website for tact, a macOS app for the Dock, desktop and windows. Soft colour gradients in six colour worlds (white by default, five dark ones), glass panels, real recordings of the app, a light and dark slider, a stage to switch through the looks and a download button.">
<meta name="description" content="{description}">
<meta name="color-scheme" content="light dark">
<link rel="canonical" href="{url}">
<link rel="alternate" hreflang="{'de' if lang == 'en' else 'en'}" href="{other_url}">
<link rel="alternate" hreflang="x-default" href="{full('en')}">
<link rel="icon" href="{up}media/icon.svg" type="image/svg+xml">
<link rel="apple-touch-icon" href="{up}media/icon-180.png">
<meta property="og:site_name" content="tact.my">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{description}">
<meta property="og:url" content="{url}">
<meta property="og:image" content="{SITE_URL}media/hero.jpg">
<script>(function(r){{r.classList.add("js");try{{var t=localStorage.getItem("tact-theme");if(t&&t!=="weiss")r.dataset.theme=t}}catch(e){{}}}})(document.documentElement)</script>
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
{body.replace('src="media/', f'src="{up}media/').replace('poster="media/', f'poster="{up}media/').replace('data-look="media/', f'data-look="{up}media/').replace('data-full="media/', f'data-full="{up}media/')}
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


KAPITEL = json.load(open(os.path.join(HERE, "kapitel.json")))


def has(name):
    return os.path.exists(os.path.join(SITE, "media", name + ".mp4"))


def video(name, label, restart=True, preload="none", zoom=True):
    r = " data-restart" if restart else ""
    z = " data-zoom" if zoom else ""
    # HEVC in 1440p, wo es geht; alle anderen Browser nehmen H.264.
    fine = f'<source src="media/{name}.hevc.mp4" type=\'video/mp4; codecs="hvc1.1.6.L153.B0"\'>' if has(name + ".hevc") else ""
    return (f'<video data-auto{r}{z} muted loop playsinline preload="{preload}" poster="media/{name}.jpg" '
            f'aria-label="{label}">{fine}<source src="media/{name}.mp4" type="video/mp4"></video>')


def chapters(name, label, names):
    """Knöpfe unter einem Video: jeder springt zu seinem Kapitel und zeigt, wie weit es ist."""
    k = KAPITEL[name]
    buttons = "".join(f'<button type="button" data-t="{t}">{names[key]}</button>' for key, t in k["kapitel"])
    return f'<div class="chips in" role="group" aria-label="{label}" data-chapters="{k["dauer"]}">{buttons}</div>'


def img(name, alt, lazy=True):
    extra = ' loading="lazy"' if lazy else ""
    return f'<img src="media/{name}.jpg" alt="{alt}" data-zoom{extra}>'


def points(items):
    return '<ul class="points in">' + "".join(f"<li>{i}</li>" for i in items) + "</ul>"


def split(id, title, lede, items, media, flip=False, chips=""):
    cls = "split" + (" split--flip" if flip else "")
    return f"""
  <section class="band" id="{id}" aria-labelledby="{id}-h" data-reveal>
    <div class="wrap {cls}">
      <div class="split__text">
        <h2 class="headline in" id="{id}-h">{title}</h2>
        <p class="lede in">{lede}</p>
        {points(items) if items else ""}{chips}
      </div>
      <div class="media glass in">{media}</div>
    </div>
  </section>"""


def centered(id, title, lede, media, chips=""):
    return f"""
  <section class="band" id="{id}" aria-labelledby="{id}-h" data-reveal>
    <div class="wrap">
      <div class="center head"><h2 class="headline in" id="{id}-h">{title}</h2><p class="lede in">{lede}</p></div>
      <div class="media glass wide in">{media}</div>
      {chips}
    </div>
  </section>"""


# Die Looks auf der Bühne, hell und dunkel im Wechsel. Jedes Bild ist eine echte Aufnahme.
LOOKS = [("pearl", "Pearl"), ("abalone", "Abalone"), ("kraft", "Kraft"), ("glyph", "Glyph"), ("vitrine", "Vitrine"),
         ("ember", "Ember"), ("keys", "Keys"), ("cyber", "Cyber"), ("gallery", "Gallery"), ("lcd", "LCD"),
         ("showroom", "Showroom"), ("macos", "macOS"), ("prism", "Prism"), ("atelier", "Atelier"), ("aero", "Aero"),
         ("nightfall", "Nightfall"), ("daylight", "Daylight"), ("ghost", "Ghost"), ("obsidian", "Obsidian"), ("shelf", "Shelf")]


def look_stage(t):
    first = LOOKS[0]
    thumbs = "".join(
        f'<button type="button" data-look="media/l-{k}.jpg" aria-pressed="{str(i == 0).lower()}">'
        f'<img src="media/t-{k}.jpg" alt="" width="264" height="174" loading="lazy"><span>{n}</span></button>'
        for i, (k, n) in enumerate(LOOKS))
    return f"""
  <section class="band" id="looks" aria-labelledby="looks-h" data-reveal>
    <div class="wrap">
      <div class="center head"><h2 class="headline in" id="looks-h">{t['looks_t']}</h2><p class="lede in">{t['looks_l']}</p></div>
      <div class="looks glass wide in">
        <div class="looks__stage"><img src="media/l-{first[0]}.jpg" alt="{t['looks_alt'].format(first[1])}" data-alt="{t['looks_alt']}" loading="lazy"></div>
        <div class="looks__row" role="group" aria-label="{t['looks_t']}">{thumbs}</div>
      </div>
    </div>
  </section>"""


def bento(t):
    def tile(cls, media, title, text):
        return f'<figure class="glass in {cls}">{media}<figcaption><b>{title}</b> {text}</figcaption></figure>'
    b = t["bento"]
    return ('<div class="bento">'
            + tile("b--big", video("k-plattenspieler", b[0][0], restart=False, zoom=False), *b[0])
            + tile("b--wide", video("k-gehege", b[1][0], restart=False, zoom=False), *b[1])
            + tile("", video("k-skulptur", b[2][0], restart=False, zoom=False), *b[2])
            + tile("", img("k-claude", b[3][0]).replace(" data-zoom", ""), *b[3])
            + tile("b--wide", video("k-equalizer", b[4][0], restart=False, zoom=False), *b[4])
            + tile("b--wide", img("k-musik", b[5][0]).replace(" data-zoom", ""), *b[5])
            + "</div>")


# ---------- Texte ----------

T = {
 "en": dict(
  title="tact.my – your Mac, the way you want it",
  desc="tact is a macOS app that reworks the Dock, desktop and windows: its own Dock, widgets, themes and a Studio to set it all up.",
  pitch="A macOS app that makes your <b>Dock, desktop and windows</b> the way you always wanted them.",
  get="Download for Mac", watch="Take a look",
  reel="A short showcase of tact: the desktop, the Dock, 3D icons, looks, volume and the clock.",
  facts_l="At a glance", facts=[("Its own Dock", "Apps, music and widgets in one bar"), ("21 looks", "From macOS to mother-of-pearl"),
         ("3D icons", "They sway, spin and flip"), ("No account", "No tracking, nothing to sign up for")],
  cmp_t="Light and dark.", cmp_l="The same desktop, two looks. Drag across.", cmp_a="Pearl", cmp_b="Abalone",
  cmp_alt_a="A light desktop with tact: Dock, widgets and a big clock in the Pearl look.", cmp_alt_b="The same desktop in the dark Abalone look.",
  dock_t="Your Dock.", dock_l="A bar that magnifies, shows what's playing and keeps your widgets close.",
  dock_p=["<b>Sort</b> apps by dragging, pull them out to remove them", "<b>Badges</b> from Mail, Discord and WhatsApp", "<b>Right-click</b> for folders and windows", "The system Dock steps aside"],
  dock_v="Apps magnify under the pointer, Mail is moved, Notes is pulled out and an app dissolves as it quits.",
  looks_t="Every look.", looks_l="Glass, paper, metal, neon. One click and the whole Dock changes.",
  looks_alt="The tact Dock in the {} look.", looks_v="The Dock changes from one look to the next.",
  icons_t="Icons with depth.", icons_l="Real 3D, lit from above. Pick how they move when you point at them.",
  icons_v="App icons in the Dock move under the pointer in six ways.", icons_c=dict(sway="Sway", tilt="Follow", spin="Spin", flip="Flip", hop="Hop", wobble="Wobble"),
  vol_t="Turn it up.", vol_l="Twelve ways to draw the volume, right in the Dock. Just drag.",
  vol_v="The volume widget in eight styles, dragged up and down.", vol_c=dict(liquid="Liquid", marbles="Marbles", fader="Fader", neon="Neon", hifi="Hi-Fi", led="LED", wave="Wave", vu="VU Meter"),
  clock_t="What a time.", clock_l="A clock as big as your desktop, in pearl, chrome or balloon. Fill it with fire or water.",
  clock_v="The desktop clock in eight styles.", clock_c=dict(Pearl="Pearl", Chrome="Chrome", Balloon="Balloon", Jelly="Jelly", Sunset="Sunset", Neon="Neon", fire="Fire", water="Water"),
  cards_t="One click, everything there.", cards_l="Every widget opens a card above the Dock.",
  cards_v="Now Playing, volume, Claude limits and crypto prices open their cards.", cards_c=dict(nowPlaying="Music", volume="Volume", claudeUsage="Claude limits", crypto="Crypto"),
  studio_t="Set up in the Studio.", studio_l="Laid out like System Settings. Every change shows up live on your screen.",
  studio_v="The Studio: desktop widgets, looks, ambience and the Dock.",
  shots=[("s-dock", "Dock"), ("s-look", "Look"), ("s-desktop", "Desktop"), ("s-ambience", "Ambience"), ("s-wallpaper", "Wallpaper"), ("s-menubar", "Menu bar")],
  shot_alt="The {} page of the tact Studio.",
  desk_t="Your desktop, lived in.", desk_l="Widgets behind your windows, on the same grid as the iPhone.",
  desk_v="A tour of the desktop: turntable, music, clock, pets and a small planetary model.",
  bento_l="Widgets up close",
  bento=[("Turntable.", "Plays whatever you play, with a tonearm that lifts and lowers."), ("Pets.", "A patch of meadow. The light follows the time of day."),
         ("Orrery.", "Turns quietly."), ("Claude limits.", "Five hours and the week."),
         ("Equalizer.", "Glass columns that follow the sound."), ("Music.", "Apple Music, Spotify or the browser.")],
  amb_t="Something in the air.", amb_l="Dust, snow, embers, fireflies, waves or fish, quietly over your wallpaper.",
  amb_v="Six ambience effects over the wallpaper.", amb_c=dict(dust="Dust", snow="Snow", embers="Embers", fireflies="Fireflies", waves="Waves", fish="Fish"),
  setup_t="Everything together.", setup_l="Clear glass, a big clock, the turntable and the words to the song right in the Dock. A setup from everyday use.",
  setup_v="A finished setup: glass Dock with live lyrics, large clock, turntable, music and Claude limits.",
  motion_t="An entrance.", motion_l="Pick how the Dock appears.",
  motion_v="The Dock appears with five different animations.", motion_c=dict(slide="Slide", bounce="Bounce", pop="Pop", float="Materialize", fade="Fade"),
  get_t="Get " + WM, get_l="For macOS 14 and later. No account, no tracking. Always at tact.my.", log="Version history", src="Source code", all="All features",
 ),
 "de": dict(
  title="tact.my – dein Mac, wie du ihn willst",
  desc="tact ist eine App für macOS, die Dock, Schreibtisch und Fenster neu macht: ein eigenes Dock, Widgets, Themes und ein Studio für alles.",
  pitch="Eine App für macOS, die <b>Dock, Schreibtisch und Fenster</b> so macht, wie du sie immer haben wolltest.",
  get="Für Mac laden", watch="Ansehen",
  reel="Ein kurzer Überblick: Schreibtisch, Dock, 3D-Icons, Looks, Lautstärke und Uhr.",
  facts_l="Auf einen Blick", facts=[("Eigenes Dock", "Apps, Musik und Widgets in einer Leiste"), ("21 Looks", "Von macOS bis Perlmutt"),
         ("3D-Icons", "Sie schwingen, drehen und überschlagen sich"), ("Kein Konto", "Kein Tracking, keine Anmeldung")],
  cmp_t="Hell und dunkel.", cmp_l="Derselbe Schreibtisch, zwei Looks. Zieh einfach rüber.", cmp_a="Pearl", cmp_b="Abalone",
  cmp_alt_a="Ein heller Schreibtisch mit tact: Dock, Widgets und große Uhr im Look Pearl.", cmp_alt_b="Derselbe Schreibtisch im dunklen Look Abalone.",
  dock_t="Dein Dock.", dock_l="Eine Leiste, die vergrößert, zeigt, was läuft, und deine Widgets dabeihat.",
  dock_p=["<b>Sortieren</b> per Ziehen, nach oben herausziehen entfernt", "<b>Badges</b> von Mail, Discord und WhatsApp", "<b>Rechtsklick</b> für Ordner und Fenster", "Das System-Dock tritt zur Seite"],
  dock_v="Apps wachsen unter dem Zeiger, Mail wird verschoben, Notizen herausgezogen, und eine App löst sich beim Beenden auf.",
  looks_t="Jeder Look.", looks_l="Glas, Papier, Metall, Neon. Ein Klick, und das ganze Dock wechselt.",
  looks_alt="Das tact Dock im Look {}.", looks_v="Das Dock wechselt von einem Look zum nächsten.",
  icons_t="Icons mit Tiefe.", icons_l="Echtes 3D mit Licht von oben. Du wählst, wie sie sich unter dem Zeiger bewegen.",
  icons_v="App-Icons im Dock bewegen sich unter dem Zeiger auf sechs Arten.", icons_c=dict(sway="Schwingen", tilt="Folgen", spin="Drehen", flip="Überschlag", hop="Hüpfen", wobble="Wackeln"),
  vol_t="Dreh auf.", vol_l="Zwölf Arten, die Lautstärke zu zeigen, direkt im Dock. Einfach ziehen.",
  vol_v="Das Lautstärke-Widget in acht Stilen, auf und ab gezogen.", vol_c=dict(liquid="Liquid", marbles="Marbles", fader="Fader", neon="Neon", hifi="Hi-Fi", led="LED", wave="Wave", vu="VU Meter"),
  clock_t="Zeit, die auffällt.", clock_l="Eine Uhr, so groß wie dein Schreibtisch: Perlmutt, Chrom oder Ballon. Auch mit Feuer oder Wasser gefüllt.",
  clock_v="Die Schreibtisch-Uhr in acht Stilen.", clock_c=dict(Pearl="Pearl", Chrome="Chrome", Balloon="Balloon", Jelly="Jelly", Sunset="Sunset", Neon="Neon", fire="Feuer", water="Wasser"),
  cards_t="Ein Klick, alles da.", cards_l="Jedes Widget klappt eine Karte über dem Dock auf.",
  cards_v="Musik, Lautstärke, Claude Limits und Krypto-Kurse öffnen ihre Karten.", cards_c=dict(nowPlaying="Musik", volume="Lautstärke", claudeUsage="Claude Limits", crypto="Krypto"),
  studio_t="Eingestellt im Studio.", studio_l="Aufgebaut wie die Systemeinstellungen. Jede Änderung siehst du sofort.",
  studio_v="Das Studio: Schreibtisch-Widgets, Looks, Ambience und das Dock.",
  shots=[("s-dock", "Dock"), ("s-look", "Look"), ("s-desktop", "Schreibtisch"), ("s-ambience", "Ambience"), ("s-wallpaper", "Hintergrund"), ("s-menubar", "Menüleiste")],
  shot_alt="Die Seite {} im Studio von tact.",
  desk_t="Dein Schreibtisch, bewohnt.", desk_l="Widgets hinter deinen Fenstern, auf dem Raster des iPhone.",
  desk_v="Ein Rundgang über den Schreibtisch: Plattenspieler, Musik, Uhr, Tiere und ein kleines Planetenmodell.",
  bento_l="Widgets aus der Nähe",
  bento=[("Plattenspieler.", "Spielt, was du spielst. Der Tonarm hebt ab und senkt sich."), ("Tiere.", "Ein Stück Wiese. Das Licht folgt der Uhrzeit."),
         ("Planetenmodell.", "Dreht sich leise."), ("Claude Limits.", "Fünf Stunden und Woche."),
         ("Equalizer.", "Glassäulen, die dem Klang folgen."), ("Musik.", "Apple Music, Spotify oder der Browser.")],
  amb_t="Es liegt was in der Luft.", amb_l="Staub, Schnee, Glut, Glühwürmchen, Wellen oder Fische, ganz ruhig über deinem Hintergrund.",
  amb_v="Sechs Ambience-Effekte über dem Hintergrund.", amb_c=dict(dust="Staub", snow="Schnee", embers="Glut", fireflies="Glühwürmchen", waves="Wellen", fish="Fische"),
  setup_t="Alles zusammen.", setup_l="Klares Glas, eine große Uhr, der Plattenspieler und der Songtext direkt im Dock. Ein Aufbau aus dem Alltag.",
  setup_v="Ein fertiger Aufbau: gläsernes Dock mit laufendem Songtext, große Uhr, Plattenspieler, Musik und Claude Limits.",
  motion_t="Ein Auftritt.", motion_l="Du wählst, wie das Dock erscheint.",
  motion_v="Das Dock erscheint mit fünf verschiedenen Animationen.", motion_c=dict(slide="Gleiten", bounce="Federn", pop="Aufploppen", float="Schweben", fade="Einblenden"),
  get_t="Hol dir " + WM, get_l="Für macOS 14 und neuer. Ohne Konto, ohne Tracking. Immer auf tact.my.", log="Versionsverlauf", src="Quellcode", all="Alle Funktionen",
 ),
}


def landing(lang):
    t = T[lang]
    u = UI[lang]
    facts = "".join(f'<div class="fact glass in"><b>{a}</b><span>{b}</span></div>' for a, b in t["facts"])
    def shot_cls(i):
        return " g--big" if i < 2 else ""
    gallery = "".join(f'<figure class="glass in{shot_cls(i)}">{img(n, t["shot_alt"].format(c))}<figcaption>{c}</figcaption></figure>' for i, (n, c) in enumerate(t["shots"]))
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
    <div class="hero__screen glass in">{video("hero", t['reel'], restart=False, preload="auto")}</div>
  </section>

  <section class="band--tight" aria-label="{t['facts_l']}" data-reveal>
    <div class="wrap facts">{facts}</div>
  </section>

  <section class="band" id="compare" aria-labelledby="compare-h" data-reveal>
    <div class="wrap">
      <div class="center head"><h2 class="headline in" id="compare-h">{t['cmp_t']}</h2><p class="lede in">{t['cmp_l']}</p></div>
      <div class="compare glass wide in">
        <div class="compare__box">
          <img src="media/hell.jpg" alt="{t['cmp_alt_a']}" loading="lazy">
          <img class="after" src="media/dunkel.jpg" alt="{t['cmp_alt_b']}" loading="lazy">
          <span class="compare__line"><span class="compare__knob"></span></span>
          <span class="compare__tag compare__tag--l">{t['cmp_a']}</span><span class="compare__tag compare__tag--r">{t['cmp_b']}</span>
          <input type="range" min="0" max="100" value="50" aria-label="{t['cmp_a']} / {t['cmp_b']}">
        </div>
      </div>
    </div>
  </section>
{split("dock", t['dock_t'], t['dock_l'], t['dock_p'], video("dock", t['dock_v']))}
{look_stage(t)}
{centered("icons", t['icons_t'], t['icons_l'], video("icons", t['icons_v']), chapters("icons", t['icons_t'], t['icons_c']))}
{split("volume", t['vol_t'], t['vol_l'], None, video("lautstaerke", t['vol_v']), flip=True, chips=chapters("lautstaerke", t['vol_t'], t['vol_c']))}
{split("cards", t['cards_t'], t['cards_l'], None, video("karten", t['cards_v']), chips=chapters("karten", t['cards_t'], t['cards_c']))}
{centered("clock", t['clock_t'], t['clock_l'], video("uhr", t['clock_v']), chapters("uhr", t['clock_t'], t['clock_c']))}

  <section class="band" id="desk" aria-labelledby="desk-h" data-reveal>
    <div class="wrap">
      <div class="center head"><h2 class="headline in" id="desk-h">{t['desk_t']}</h2><p class="lede in">{t['desk_l']}</p></div>
      <div class="media glass wide in">{video("schreibtisch", t['desk_v'])}</div>
    </div>
    <div class="wrap" role="group" aria-label="{t['bento_l']}" data-reveal>{bento(t)}</div>
  </section>
{centered("ambience", t['amb_t'], t['amb_l'], video("ambience", t['amb_v']), chapters("ambience", t['amb_t'], t['amb_c'])) if has("ambience") else ""}
{centered("setup", t['setup_t'], t['setup_l'], video("aufbau", t['setup_v']))}
{split("motion", t['motion_t'], t['motion_l'], None, video("erscheinen", t['motion_v']), chips=chapters("erscheinen", t['motion_t'], t['motion_c']))}

  <section class="band" id="studio" aria-labelledby="studio-h" data-reveal>
    <div class="wrap">
      <div class="center head"><h2 class="headline in" id="studio-h">{t['studio_t']}</h2><p class="lede in">{t['studio_l']}</p></div>
      <div class="media glass wide in">{video("studio", t['studio_v'])}</div>
    </div>
    <div class="wrap" data-reveal><div class="gallery">{gallery}</div></div>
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
   ("dock", "Dock", "Your apps, running programs, widgets and the bin.", ["Sort by dragging, pull out to remove", "Badges from Mail, Discord, WhatsApp", "Right-click for folders and windows", "Dissolve, sink or fade when an app quits"]),
   ("looks", "Looks", "21 themes, or a look of your own for the Dock, desktop and menu bar.", ["Mother-of-pearl, Liquid Glass, paper, metal", "Tint, corners, borders, font", "Save and share your own looks"]),
   ("icons", "3D icons", "App icons as real models, lit from above.", ["Sway, follow, spin, flip, hop, wobble", "One motion for pointing, one for launching", "The bin and Downloads move too"]),
   ("lautstaerke", "Volume", "Drag the tile and the sound follows at once.", ["Twelve styles, nine colour gradients", "Colours from the cover, if you like", "A volume for each app"]),
   ("karten", "Cards", "Click a widget and its card opens above the Dock.", ["Claude limits: five hours and the week", "Crypto prices with a chart", "Music: Apple Music, Spotify, browser video", "Lyrics that scroll along"]),
   ("uhr", "Clock", "As large as you like, anywhere on the desktop.", ["Pearl, chrome, balloon, jelly, neon", "Fire, embers, water, aurora, glitter, snow in the digits", "Can stand behind what is in your wallpaper"]),
   ("schreibtisch", "Desktop", "Widgets behind your windows, on the iPhone grid.", ["Turntable, pets, equalizer and sculptures in 3D", "Music, lyrics, Claude, weather, event, battery, note", "Ambience: dust, snow, embers, fireflies, waves, fish"]),
   ("erscheinen", "Entrance", "How the Dock appears after full screen and at launch.", ["Slide, bounce, pop, materialize, fade"]),
   ("fenster", "Windows", "Windows snap into place and always end above the Dock.", ["⌘1 left, ⌘2 right, ⌘0 full", "⌘H hides only the Studio"]),
   ("studio", "Studio", "Everything in one window, live on your screen.", ["Dock, desktop, menu bar, clock, ambience, gadgets", "Look, wallpaper, settings", "Scenes like Work, Evening and Present"]),
  ],
  keys="Shortcuts", keys_l="<kbd>⌃⌥⌘T</kbd> show or hide everything · <kbd>⌃⌥⌘E</kbd> Studio · <kbd>⌃⌥⌘S</kbd> next scene · <kbd>⌃⌥⌘ Space</kbd> play/pause"),
 "de": dict(title="Funktionen – tact.my", head="Funktionen", lede="Alles, was tact heute kann, in Ruhe angesehen.", get="Für Mac laden",
  groups=[
   ("dock", "Dock", "Deine Apps, laufende Programme, Widgets und der Papierkorb.", ["Sortieren per Ziehen, herausziehen entfernt", "Badges von Mail, Discord, WhatsApp", "Rechtsklick für Ordner und Fenster", "Auflösen, Sinken, Verblassen beim Beenden"]),
   ("looks", "Looks", "21 Themes oder ein eigener Look für Dock, Schreibtisch und Menüleiste.", ["Perlmutt, Liquid Glass, Papier, Metall", "Tönung, Ecken, Rahmen, Schrift", "Eigene Looks speichern und teilen"]),
   ("icons", "3D-Icons", "App-Icons als echte Modelle, mit Licht von oben.", ["Schwingen, Folgen, Drehen, Überschlag, Hüpfen, Wackeln", "Eine Bewegung fürs Zeigen, eine fürs Starten", "Papierkorb und Downloads machen mit"]),
   ("lautstaerke", "Lautstärke", "An der Kachel ziehen, und der Ton folgt sofort.", ["Zwölf Stile, neun Farbverläufe", "Auf Wunsch in den Farben des Covers", "Eine Lautstärke für jede App"]),
   ("karten", "Karten", "Ein Klick auf ein Widget öffnet seine Karte über dem Dock.", ["Claude Limits: fünf Stunden und Woche", "Krypto-Kurse mit Verlauf", "Musik: Apple Music, Spotify, Videos im Browser", "Songtexte, die mitlaufen"]),
   ("uhr", "Uhr", "So groß du willst, überall auf dem Schreibtisch.", ["Pearl, Chrome, Balloon, Jelly, Neon", "Feuer, Glut, Wasser, Polarlicht, Glitzer, Schnee in den Ziffern", "Kann hinter dem Motiv im Hintergrundbild stehen"]),
   ("schreibtisch", "Schreibtisch", "Widgets hinter deinen Fenstern, auf dem Raster des iPhone.", ["Plattenspieler, Tiere, Equalizer und Skulpturen in 3D", "Musik, Songtexte, Claude, Wetter, Termin, Akku, Notiz", "Ambience: Staub, Schnee, Glut, Glühwürmchen, Wellen, Fische"]),
   ("erscheinen", "Auftritt", "Wie das Dock nach dem Vollbild und beim Start erscheint.", ["Gleiten, Federn, Aufploppen, Schweben, Einblenden"]),
   ("fenster", "Fenster", "Fenster rasten ein und enden immer über dem Dock.", ["⌘1 links, ⌘2 rechts, ⌘0 ganz", "⌘H blendet nur das Studio aus"]),
   ("studio", "Studio", "Alles in einem Fenster, live auf deinem Bildschirm.", ["Dock, Desktop, Menüleiste, Uhr, Ambience, Gadgets", "Look, Hintergrund, Einstellungen", "Szenen wie Work, Evening und Present"]),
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
    <article class="{cls}" id="{name}" data-reveal>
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
 "en": [("Lyrics", "2026-12-25", "25 December 2026", ["Lyrics widget: the line being sung in the Dock, the whole song on the desktop.", "Claude limits show only real numbers, with sign-in from the widget.", "Music and Spotify follow the volume while you drag.", "Uses less memory and processor time."]),
        ("3D widgets and volume", "2026-12-22", "22 December 2026", ["Turntable, pets and equalizer as 3D models.", "Nine new volume styles and colour gradients.", "Looks chosen for everything reach the Dock too."]),
        ("Pearl and Abalone", "2026-12-21", "21 December 2026", ["Two themes in mother-of-pearl.", "App icons, clock and sculptures in real 3D.", "Choose how the 3D icons move."]),
        ("Clock and ambience", "2026-12-16", "16 December 2026", ["Ambience on the desktop: dust, snow, embers, fireflies, waves and fish.", "Textures in the clock's digits, soft edges, light and shade.", "Drag an app up out of the Dock to remove it.", "The Studio in the Apple design."]),
        ("Liquid Glass", "2026-12-15", "15 December 2026", ["The Vitrine theme with real Liquid Glass.", "Widgets on the iPhone grid, an equalizer with new visualizers.", "The desktop fits smaller screens."]),
        ("Claude, pets and a turntable", "2026-12-14", "14 December 2026", ["Claude limits through Claude Code's status line.", "A garden with pets and a pixel cat on the Dock.", "Turntable, new themes, volume per app."]),
        ("tact Dock", "2026-12-11", "11 December 2026", ["Its own Dock with apps, widgets and the bin.", "Windows snap into place above the Dock.", "Widgets for crypto, Claude limits, unread and an equalizer."])],
 "de": [("Songtexte", "2026-12-25", "25. Dezember 2026", ["Lyrics-Widget: im Dock die gesungene Zeile, auf dem Schreibtisch der ganze Text.", "Claude Limits zeigen nur noch echte Zahlen, mit Anmeldung im Widget.", "Musik und Spotify folgen der Lautstärke schon beim Ziehen.", "Braucht weniger Speicher und Rechenzeit."]),
        ("3D-Widgets und Lautstärke", "2026-12-22", "22. Dezember 2026", ["Plattenspieler, Tiere und Equalizer als 3D-Modelle.", "Neun neue Stile und Farbverläufe für die Lautstärke.", "Looks für alles gelten auch im Dock."]),
        ("Pearl und Abalone", "2026-12-21", "21. Dezember 2026", ["Zwei Themes in Perlmutt.", "App-Icons, Uhr und Skulpturen in echtem 3D.", "Bewegungen der 3D-Icons wählbar."]),
        ("Uhr und Ambience", "2026-12-16", "16. Dezember 2026", ["Ambience auf dem Schreibtisch: Staub, Schnee, Glut, Glühwürmchen, Wellen und Fische.", "Texturen in den Ziffern der Uhr, weiche Kanten, Licht und Schatten.", "Apps nach oben aus dem Dock ziehen entfernt sie.", "Das Studio im Apple-Design."]),
        ("Liquid Glass", "2026-12-15", "15. Dezember 2026", ["Das Theme Vitrine mit echtem Liquid Glass.", "Widgets auf dem Raster des iPhone, Equalizer mit neuen Visualizern.", "Der Schreibtisch passt auf kleinere Bildschirme."]),
        ("Claude, Tiere und Plattenspieler", "2026-12-14", "14. Dezember 2026", ["Claude Limits über die Statuszeile von Claude Code.", "Ein Gehege mit Tieren und eine Pixelkatze auf dem Dock.", "Plattenspieler, neue Themes, Lautstärke pro App."]),
        ("tact Dock", "2026-12-11", "11. Dezember 2026", ["Ein eigenes Dock mit Apps, Widgets und Papierkorb.", "Fenster rasten über dem Dock ein.", "Widgets für Krypto, Claude Limits, Ungelesenes und Equalizer."])],
}
D = {
 "en": dict(title="Download – tact.my", head="Get " + WM, lede="Version 0.1.0 for macOS 14 and later. Real Liquid Glass on macOS 26.",
            meta="Disk image · Apple Silicon · 25 December 2026", btn="Download", src="Source code", src_l="Swift, SwiftUI and AppKit. Built with one command.",
            build="# build and run", gh="View on GitHub", first="First launch", first_l="macOS only asks for what you turn on.",
            perm=["<b>Accessibility</b> for snapping windows", "<b>Calendar</b> for the next event", "<b>Automation</b> for Music and Spotify"], log="Version history"),
 "de": dict(title="Download – tact.my", head="Hol dir " + WM, lede="Version 0.1.0 für macOS 14 und neuer. Auf macOS 26 mit echtem Liquid Glass.",
            meta="Disk-Image · Apple Silicon · 25. Dezember 2026", btn="Herunterladen", src="Quellcode", src_l="Swift, SwiftUI und AppKit. Gebaut mit einem Befehl.",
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
