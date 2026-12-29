#!/usr/bin/env python3
"""Regie für die Website-Clips: welche Aufnahme, welcher Moment, welche Kamera.

    python3 tools/regie.py <aufnahmen> <zwischenordner> [clip …]

Schreibt je Clip eine JSON-Datei für film.swift und die Kapitelzeiten nach tools/kapitel.json;
daraus macht pages.py die Unterpunkte der Hauptfunktionen.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from kamera import BLENDE, FPS, Aufnahme, Einstellung as E, Schnitt as S, clip, smooth  # noqa: E402

A, OUT = sys.argv[1], sys.argv[2]
ONLY = set(sys.argv[3:])
os.makedirs(OUT, exist_ok=True)


class Lager(dict):
    def __missing__(self, name):
        self[name] = Aufnahme(A, name)
        return self[name]


R = Lager()
BUEHNE = 3 / 2         # Seitenverhältnis der Bühne neben den Hauptfunktionen
clips, kapitel = {}, {}


def buehne(f):
    """Ein Clip für die Bühne. f liefert Gruppen: (Kapitel, [Einstellung, …]); dazwischen wird überblendet."""
    if ONLY and f.__name__ not in ONLY:
        return f
    gruppen, blende = f()
    teile, marken, t = [], [], 0
    for name, shots in gruppen:
        marken.append([name, t])
        for s in shots:
            teile += [s, S(BLENDE, blende)]
            t += round(s.dur * FPS) / FPS
    c = clip(f.__name__, teile[:-1], S(BLENDE, blende), BUEHNE)
    c.update(hevc=1800, h264=1440)
    clips[f.__name__] = c
    kapitel[f.__name__] = {"kapitel": [[n, round(max(0, m - blende), 3)] for n, m in marken], "dauer": round(t, 3)}
    return f


def steht(name, src, at, dur, blende=.6, **mehr):
    """Der ganze Bildschirm, ohne Kamerafahrt, mit weicher Schleife."""
    if ONLY and name not in ONLY:
        return
    a = R[src]
    n, k = int(round(dur * FPS)), int(round(blende * FPS))
    cam = [2560, 1440, 5120, 0]

    def layer(t, o):
        return {"s": 0, "t": round(at + t, 4), "a": cam, "b": cam, "o": round(o, 4)}
    frames = []
    for i in range(n):
        ls = [layer(i / FPS, 1)]
        if i >= n - k:                      # das Ende geht in die Zeit vor dem Anfang über
            ls.append(layer((i - n) / FPS, smooth((i - n + k) / k)))
        frames.append(ls)
    clips[name] = {"name": name, "sources": [a.name], "fps": FPS, "frames": frames, **mehr}


# ---------- Einstieg: dein Schreibtisch, einmal am Dock entlang ----------
steht("start", "start", 2.3, 7.6, .5)


# ---------- Dock ----------
@buehne
def dock():
    c, v, l = R["owncards"], R["ownvolume"], R["ownlooks"]
    karten = [E(c, c.t("card:" + n) - .55, 2.7, [(0, x, 1330, w)], feder=1.3, start=(x - 90, 1330, w * 1.12))
              for n, x, w in (("nowPlaying", 1560, 960), ("volume", 1745, 760), ("claudeUsage", 1880, 760), ("lyrics", 2030, 860))]
    laut = [E(v, v.t("volume:" + n) - .1, 2.0, [(0, 1745, 1330, 640)], feder=1, start=(1715, 1330, 690)) for n in ("fader", "led", "wave", "vu", "slider")]
    kleid = []
    for i, n in enumerate(["obsidian", "daylight", "ember", "aero", "cyber", "kraft", "nightfall", "lcd", "prism", "keys", "glyph", "graphite"]):
        x0, x1 = (1520, 1460) if i % 2 else (1460, 1520)
        kleid.append(E(l, l.t("look:" + n) + .5, .66, [(0, x1, 1330, 940)], feder=1.2, start=(x0, 1330, 980)))
    # Einer von Hand: Material, Ecken, Farbe, Schrift, Icons, rund
    selbst = E(l, l.t("look:own-material") - .5, 6.4, [(0, 1440, 1330, 1080)], speed=1.3, feder=.8, start=(1520, 1330, 960))
    return [("widgets", karten), ("volume", laut), ("looks", kleid + [selbst])], .1


# ---------- Menüleiste ----------
@buehne
def menubar():
    m = R["menubar"]
    # Der Zeiger steht schon auf dem Song; der Termin steht in der Reihe daneben (siehe Flicken unten).
    at, ende, menu = m.t("item:nowPlaying") + .15, m.t("menu-close") + .5, m.t("menu")
    fahrt = E(m, at, ende - at, [(0, 1650, 0, 800), (menu - at - .3, 1810, 0, 620)], feder=1.8)
    return [("items", [fahrt]), ("menu", [])], .3


# ---------- Widgets: eine ruhige Fahrt über den Schreibtisch ----------
@buehne
def widgets():
    a = R["start"]
    halt = [("music", 330, 330, 640), ("equalizer", 420, 190, 640), ("clock", 1301, 370, 1360), ("claude", 440, 330, 560),
            ("clipboard", 440, 500, 560), ("turntable", 300, 560, 640)]
    d = 2.9
    fahrt = E(a, .5, d * len(halt), [(i * d, x, y, w) for i, (_, x, y, w) in enumerate(halt)], feder=3.6)
    return [("music", [fahrt])], .3


# ---------- Ambience ----------
@buehne
def ambience():
    a = R["ownambience"]
    # Die Effekte sind zart: nah heran, dorthin, wo der Hintergrund dunkel ist.
    orte = [("snow", 1285, 500, 1330), ("embers", 420, 1160, 800), ("fireflies", 560, 560, 1160), ("fish", 1960, 960, 1160),
            ("waves", 900, 1130, 1250), ("dust", 420, 780, 800)]
    return [(n, [E(a, a.t("ambience:" + n) + .6, 3.3, [(0, x, y, w * .92)], feder=.9, start=(x, y, w))]) for n, x, y, w in orte], .3


if "menubar" in clips:
    m, tact, termin = R["menubar"], R["menubar"].rect("place:tact"), R["menubar"].rect("place:nextEvent")
    x = round((tact[0] + tact[2]) * 2) + 10
    # Rechts von tact stehen die Symbole anderer Apps, dazwischen der Termin. Darüber liegt der leere
    # Hintergrund aus einer Aufnahme ohne Leiste, und der Termin rückt an tact heran.
    clips["menubar"]["flicken"] = [{"auf": "menubar", "aus": "leiste-leer", "t": 1.0, "r": [x, 0, 5120 - x, 60],
                                    "inhalt": {"t": m.t("card") + 1, "x": round(termin[0] * 2), "breite": round(termin[2] * 2)}}]
    kapitel["menubar"]["kapitel"] = [["items", 0], ["menu", round(m.t("menu") - m.t("item:nowPlaying") - .15 - .3 - .3, 3)]]
if "widgets" in kapitel:                    # eine Fahrt, mehrere Kapitel
    k = kapitel["widgets"]
    k["kapitel"] = [[n, round(max(0, i * 2.9 - .3), 3)] for i, n in enumerate(["music", "equalizer", "clock", "claude", "clipboard", "turntable"])]

for n, c in clips.items():
    json.dump(c, open(os.path.join(OUT, n + ".json"), "w"))
    print(n, round(len(c["frames"]) / 60, 2), "s")
p = os.path.join(HERE, "kapitel.json")
alt = json.load(open(p)) if os.path.exists(p) and ONLY else {}
alt.update(kapitel)
json.dump(alt, open(p, "w"), indent=1, ensure_ascii=False)
