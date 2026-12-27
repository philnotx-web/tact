#!/usr/bin/env python3
"""Regie für die Website-Clips: welche Aufnahme, welcher Moment, welche Kamera.

    python3 tools/regie.py <aufnahmen> <zwischenordner> [clip …]

Schreibt je Clip eine JSON-Datei für film.swift und, bei Clips mit Kapiteln,
die Zeiten nach tools/kapitel.json (daraus macht pages.py die Knöpfe unter dem Video).
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from kamera import BLENDE, FPS, PX, Aufnahme, Einstellung as E, Schnitt as S, clip, hinaus, hinein, schwenk, smooth  # noqa: E402

A, OUT = sys.argv[1], sys.argv[2]
ONLY = set(sys.argv[3:])
os.makedirs(OUT, exist_ok=True)


class Lager(dict):
    def __missing__(self, name):
        self[name] = Aufnahme(A, name)
        return self[name]


R = Lager()
RAND = 1371            # Mitte des Docks von oben
clips, kapitel = {}, {}


def mx(a, plus=0):
    return lambda t: a.mouse(t)[0] + plus


def film(f):
    if not ONLY or f.__name__ in ONLY:
        teile, extra = f()
        c = clip(f.__name__, teile, extra.get("loop"))
        clips[f.__name__] = c
        if "kapitel" in extra:
            t, out = 0, []
            vorn = extra["loop"].dauer if extra.get("loop") else 0
            for name, einst in zip(extra["kapitel"], teile[0::2]):
                if name:
                    out.append([name, round(max(0, t - vorn), 3)])
                t += round(einst.dur * 60) / 60
            kapitel[f.__name__] = {"kapitel": out, "dauer": round(t, 3)}
    return f


# ---------- Eröffnung ----------
@film
def hero():
    h, l, m, d, c, v = R["hero"], R["looks"], R["motion"], R["desk"], R["clocks"], R["volumes"]
    t = h.t("dock")
    teile = [
        # Der Schreibtisch steht, das Dock federt herein, die Kamera geht mit hinunter.
        E(h, t - .55, 2.5, [(0, 1280, 720, 2560), (.45, 1280, 1140, 1560)], feder=3.0),
        S(schwenk(-1, .1, dreh=-2), .30),
        # Der Zeiger läuft über die Icons, ganz nah.
        E(h, h.t("sweep") + .15, 2.5, [(0, mx(h, 70), 1330, 660)], feder=4.2),
        S(hinein(.66), .28),
        E(m, m.t("motion:flip") + .25, 2.0, [(0, mx(m, 40), 1336, 560, -2)], feder=4),
        S(schwenk(0, -1), .30),
    ]
    for i, (name, x) in enumerate([("glyph", 760), ("cyber", 1250), ("abalone", 1700)]):
        teile += [E(l, l.t("look:" + name) + .55, .95, [(0, x, 1360, 900), (.0, x + 90, 1360, 860)], feder=2),
                  S([schwenk(1, 0), hinaus(.5), schwenk(-1, 0, dreh=3)][i], .22)]
    teile += [
        E(v, v.t("volume:liquid") - .1, 1.9, [(0, 1700, 1350, 620), (.2, 1722, 1356, 520)], feder=3),
        S(schwenk(0, -1.05), .32),
        E(d, d.t("deck") + .5, 2.6, [(0, 330, 330, 900), (.5, 300, 420, 760)], feder=2.4),
        S(schwenk(1, 0, dreh=2), .32),
        E(d, d.t("pets") + .75, 2.4, [(0, 2250, 500, 760), (.3, 2324, 502, 620)], feder=2.6),
        S(hinaus(.6), .30),
        E(c, c.t("clock:Balloon") + .1, 2.2, [(0, 1280, 460, 1760), (.2, 1280, 440, 1500)], feder=2.2),
        S(BLENDE, .45),
    ]
    teile = teile[:-1]
    return teile, {"loop": S(BLENDE, .5)}


# ---------- Dock ----------
@film
def dock():
    r, so, q, a = R["run"], R["sorting"], R["quit"], R["appear"]
    return [
        E(r, r.t("sweep") - .2, 4.6, [(0, mx(r, 120), 1300, 1150)], feder=3.4, start=(520, 1240, 1500)),
        S(hinein(.6), .28),
        E(so, so.t("lift") - .25, 2.8, [(0, mx(so, 0), 1320, 760)], feder=3.2),
        S(schwenk(1, 0, dreh=2), .28),
        E(so, so.t("pull") - .1, 3.0, [(0, lambda t: so.mouse(t)[0], lambda t: min(1330, so.mouse(t)[1] + 60), 860)], feder=3.4),
        S(schwenk(-1, 0, dreh=-2), .30),
        E(q, q.t("quit:dissolve") - .5, 2.4, [(0, 1420, 1350, 720), (.3, 1413, 1356, 560)], feder=3),
    ], {"loop": S(hinaus(.6), .32)}


# ---------- 3D-Icons: eine Bewegung nach der anderen ----------
@film
def icons():
    m = R["motion"]
    namen = ["sway", "tilt", "spin", "flip", "hop", "wobble"]
    teile = []
    for i, n in enumerate(namen):
        rechts = i % 2 == 0
        teile += [E(m, m.t("motion:" + n) + .12, 2.6, [(0, mx(m, 50 if rechts else -50), 1326, 700)], feder=4.4),
                  S(BLENDE, .16)]
    return teile[:-1], {"loop": S(BLENDE, .2), "kapitel": namen}


# ---------- Lautstärke ----------
@film
def lautstaerke():
    v = R["volumes"]
    namen = ["liquid", "marbles", "fader", "neon", "hifi", "led", "wave", "vu"]
    arten = [schwenk(1, 0), hinein(.5), schwenk(-1, 0), schwenk(0, -1), hinaus(.5), schwenk(1, 0), schwenk(-1, 0), schwenk(0, -1)]
    teile = []
    for i, n in enumerate(namen):
        x, y, w, h = v.rect("volume:" + n)
        cx, cy = x + w / 2, y + h / 2
        teile += [E(v, v.t("volume:" + n) - .25, 2.35, [(0, cx - 10, cy - 14, 470), (.9, cx + 12, cy - 10, 430)], feder=2.4), S(arten[i], .24)]
    return teile[:-1], {"loop": S(arten[-1], .24), "kapitel": namen}


# ---------- Uhr ----------
@film
def uhr():
    c = R["clocks"]
    namen = ["Pearl", "Chrome", "Balloon", "Jelly", "Sunset", "Neon", "fire", "water"]
    teile = []
    for i, n in enumerate(namen):
        d = 1.7 if i < 6 else 2.5
        a, b = ((1235, 1330) if i % 2 == 0 else (1330, 1235))
        nah, weit = ((1640, 1540) if i % 2 == 0 else (1540, 1640))
        if n == "Neon":       # läuft breiter als die anderen
            nah, weit = nah + 260, weit + 260
        teile += [E(c, c.t("clock:" + n) + .1, d, [(0, b, 430, weit)], feder=1.5, start=(a, 440, nah)), S(BLENDE, .09)]
    return teile[:-1], {"loop": S(BLENDE, .09), "kapitel": namen}


# ---------- Karten ----------
@film
def karten():
    c = R["cards"]
    out = []
    for n, x, y, w in [("nowPlaying", 1489, 1090, 1010), ("volume", 1715, 1210, 800), ("claudeUsage", 1840, 1190, 860), ("crypto", 1900, 1210, 860)]:
        out += [E(c, c.t("card:" + n) - .55, 3.0, [(0, x, 1330, 720), (.55, x, y, w)], feder=3.6)]
    return [out[0], S(schwenk(1, 0), .26), out[1], S(hinein(.5), .26), out[2], S(schwenk(1, 0, dreh=2), .26), out[3]], \
        {"loop": S(hinaus(.6), .30), "kapitel": ["nowPlaying", "volume", "claudeUsage", "crypto"]}


# ---------- Erscheinen ----------
@film
def erscheinen():
    a = R["appear"]
    namen = ["slide", "bounce", "pop", "float", "fade"]
    teile = []
    for n in namen:
        teile += [E(a, a.t("in:" + n) - .06, 2.1, [(0, 1280, 1190, 1760)], feder=1, speed=.75), S(BLENDE, .12)]
    return teile[:-1], {"loop": S(BLENDE, .12), "kapitel": namen}


# ---------- Schreibtisch ----------
@film
def schreibtisch():
    d = R["desk"]
    return [
        E(d, .9, 2.4, [(0, 1280, 720, 2560), (.5, 900, 520, 1700)], feder=2.0),
        S(schwenk(-1, 0, dreh=-2), .30),
        E(d, d.t("deck") + .6, 3.0, [(0, 250, 240, 760), (.8, 236, 300, 640)], feder=2.2),
        S(schwenk(0, 1), .28),
        E(d, d.t("cover") + .5, 3.2, [(0, 236, 560, 640), (1.3, 236, 660, 700)], feder=2.4),
        S(schwenk(1, 0, dreh=2), .32),
        E(d, d.t("clock") + .7, 2.9, [(0, 1100, 300, 1300), (.6, 1440, 290, 1240)], feder=1.6),
        S(schwenk(1, 0), .30),
        E(d, d.t("pets") + .8, 4.0, [(0, 2280, 500, 700), (.4, 2324, 505, 560)], feder=2.2),
        S(schwenk(0, -1), .28),
        E(d, d.t("orrery") + .5, 2.4, [(0, 2324, 260, 660), (.5, 2300, 330, 900)], feder=2.0),
    ], {"loop": S(hinaus(.6), .34)}


# ---------- Ambience ----------
@film
def ambience():
    a = R["ambience"]
    namen = ["dust", "snow", "embers", "fireflies", "waves", "fish"]
    # Die Effekte sind zart: nah heran, dorthin, wo der Hintergrund dunkel ist.
    orte = {"dust": (900, 900, 700), "snow": (760, 890, 1060), "embers": (420, 1215, 800), "fireflies": (900, 890, 1040),
            "waves": (900, 1130, 1300), "fish": (1970, 850, 1180)}
    teile = []
    for n in namen:
        x, y, w = orte[n]
        teile += [E(a, a.t("ambience:" + n) + .6, 3.3, [(0, x, y, w * .9)], feder=.9, start=(x, y, w)), S(BLENDE, .3)]
    return teile[:-1], {"loop": S(BLENDE, .3), "kapitel": namen}


# ---------- Ein eingerichteter Schreibtisch, wie er im Alltag läuft ----------
@film
def aufbau():
    a = R["layoutsea"]
    return [
        E(a, 1.0, 2.6, [(0, 1280, 720, 2560), (.8, 1000, 560, 1800)], feder=1.9),
        S(schwenk(0, 1), .30),
        E(a, a.t("sweep") + .1, 3.6, [(0, mx(a, 90), 1330, 900)], feder=3.6),
        S(schwenk(1, 0, dreh=2), .28),
        E(a, a.t("lyrics") - .1, 5.0, [(0, 2060, 1330, 760), (.35, 2020, 1140, 860)], feder=3.0),
        S(schwenk(-1, 0, dreh=-2), .32),
        E(a, a.t("deck") + .5, 3.6, [(0, 280, 560, 820), (.4, 270, 420, 940)], feder=2.2),
    ], {"loop": S(hinaus(.6), .34)}


# ---------- Studio ----------
@film
def studio():
    s = R["studio"]
    x, y, w, h = s.rect("page:look")
    mitte = (x + w / 2, y + h / 2)
    return [
        E(s, s.t("page:desktop") + .3, 3.0, [(0, *mitte, 1560), (1.2, mitte[0] + 90, mitte[1] - 60, 1180)], feder=2.2),
        S(schwenk(0, 1), .28),
        E(s, s.t("page:look") + .2, 4.0, [(0, mitte[0] + 60, mitte[1] + 60, 1250), (.7, 1280, 1000, 1500)], feder=2.4),
        S(hinein(.5), .28),
        E(s, s.t("page:ambience") + .3, 2.5, [(0, mitte[0] + 90, mitte[1] - 40, 1300), (.6, mitte[0] + 120, mitte[1] - 90, 1080)], feder=2.2),
        S(schwenk(0, -1), .28),
        E(s, s.t("page:dock") + .1, 1.9, [(0, *mitte, 1400)], feder=2.2),
    ], {"loop": S(hinaus(.5), .30)}


# ---------- Fenster ----------
@film
def fenster():
    s = R["snap"]
    return [E(s, .5, 6.2, [(0, 1280, 720, 2560)], feder=1)], {"loop": S(BLENDE, .3)}


# ---------- Looks: das Dock steht still, nur das Theme wechselt ----------
@film
def looks():
    l = R["looks"]
    namen = ["macos", "pearl", "abalone", "keys", "glyph", "vitrine", "kraft", "cyber", "gallery", "ember", "lcd", "obsidian"]
    teile = []
    for i, n in enumerate(namen):
        a, b = ((1900, 1820) if i % 2 == 0 else (1820, 1900))
        teile += [E(l, l.t("look:" + n) + .62, .92, [(0, 1280, 1330, b)], feder=1.2, start=(1280, 1330, a)), S(BLENDE, .10)]
    return teile[:-1], {"loop": S(BLENDE, .10)}


# ---------- Kacheln: Widgets aus der Nähe, stehende Kamera, weiche Schleife ----------
def kachel(name, src, at, dur, x, y, w, ratio, blende=.6):
    if ONLY and name not in ONLY:
        return
    a = R[src]
    cam = [round(v * PX, 2) for v in (x, y, w)] + [0]
    n, k = int(round(dur * FPS)), int(round(blende * FPS))

    def layer(t, o):
        return {"s": 0, "t": round(at + t, 4), "a": cam, "b": cam, "o": round(o, 4)}
    frames = []
    for i in range(n):
        ls = [layer(i / FPS, 1)]
        if i >= n - k:                      # das Ende geht in die Zeit vor dem Anfang über
            ls.append(layer((i - n) / FPS, smooth((i - n + k) / k)))
        frames.append(ls)
    clips[name] = {"name": name, "sources": [a.name], "fps": FPS, "frames": frames, "ratio": ratio, "width": 1040}


kachel("k-plattenspieler", "studio", 2.0, 7.2, 236, 230, 440, 1)
kachel("k-gehege", "studio", 2.0, 9.0, 2324, 500, 468, 16 / 9)
kachel("k-skulptur", "studio", 2.0, 8.0, 2322, 244, 400, 1)
kachel("k-equalizer", "studio", 2.0, 7.0, 236, 684, 440, 16 / 9)

for n, c in clips.items():
    json.dump(c, open(os.path.join(OUT, n + ".json"), "w"))
    print(n, round(len(c["frames"]) / 60, 2), "s")
p = os.path.join(HERE, "kapitel.json")
alt = json.load(open(p)) if os.path.exists(p) else {}
alt.update(kapitel)
json.dump(alt, open(p, "w"), indent=1, ensure_ascii=False)
