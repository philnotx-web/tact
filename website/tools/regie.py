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
    y = 1440 - mehr["falte"][0] / 2 if "falte" in mehr else 1440
    cam = [2560, y, 5120, 0]

    def layer(t, o):
        return {"s": 0, "t": round(at + t, 4), "a": cam, "b": cam, "o": round(o, 4)}
    frames = []
    for i in range(n):
        ls = [layer(i / FPS, 1)]
        if i >= n - k:                      # das Ende geht in die Zeit vor dem Anfang über
            ls.append(layer((i - n) / FPS, smooth((i - n + k) / k)))
        frames.append(ls)
    clips[name] = {"name": name, "sources": [a.name], "fps": FPS, "frames": frames, **mehr}


# ---------- Einstieg: dein Schreibtisch, einmal 16:9 und einmal für breite Browserfenster ----------
steht("start", "layout", 3.55, 5.0, .45)
steht("start-breit", "layout", 3.55, 5.0, .45, ratio=2.0, falte=[320, 1560, 2240])


# ---------- Dock ----------
@buehne
def dock():
    a, v, l = R["layout"], R["volumes"], R["looks"]
    laut = [E(v, v.t("volume:" + n) - .1, 2.1, [(0, 1700, 1330, 720)], feder=1, start=(1670, 1330, 760)) for n in ("fader", "hifi", "led", "vu")]
    kleid = []
    for i, n in enumerate(["pearl", "abalone", "kraft", "vitrine", "ember", "keys", "gallery", "cyber", "lcd", "glyph", "prism", "macos"]):
        x0, x1 = (1500, 1440) if i % 2 else (1440, 1500)
        kleid.append(E(l, l.t("look:" + n) + .62, .72, [(0, x1, 1330, 1180)], feder=1.2, start=(x0, 1330, 1220)))
    return [
        ("widgets", [E(a, 5.7, 8.3, [(0, 1800, 1330, 900), (2.6, 2050, 1160, 860)], feder=1.9, start=(1500, 1330, 1000))]),
        ("volume", laut),
        ("looks", kleid),
    ], .1


# ---------- Widgets: eine ruhige Fahrt über den Schreibtisch ----------
@buehne
def widgets():
    a = R["layout"]
    halt = [("music", 330, 330, 640), ("equalizer", 420, 190, 640), ("clock", 1301, 370, 1360), ("claude", 440, 330, 560),
            ("clipboard", 440, 500, 560), ("turntable", 300, 560, 640)]
    d = 2.9
    fahrt = E(a, .5, d * len(halt), [(i * d, x, y, w) for i, (_, x, y, w) in enumerate(halt)], feder=3.6)
    return [("music", [fahrt])], .3


# ---------- Ambience ----------
@buehne
def ambience():
    a = R["ambience"]
    # Die Effekte sind zart: nah heran, dorthin, wo der Hintergrund dunkel ist, und unter der Uhr.
    orte = [("snow", 760, 900, 1020), ("embers", 420, 1160, 800), ("fireflies", 900, 900, 1000), ("fish", 1960, 960, 1160),
            ("waves", 900, 1130, 1250), ("dust", 900, 900, 700)]
    return [(n, [E(a, a.t("ambience:" + n) + .6, 3.3, [(0, x, y, w * .92)], feder=.9, start=(x, y, w))]) for n, x, y, w in orte], .3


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
