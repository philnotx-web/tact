#!/usr/bin/env python3
"""Schnittliste für die Website-Clips: schreibt edits.json für cut.swift.

Alle Koordinaten in Pixeln der 5K-Aufnahmen (5120 × 2880, oben links 0,0).
Ein Keyframe ist [Sekunde in der Einstellung, Mitte x, Mitte y, Breite].
Breiten unter 1920 würden beim 1080p-Clip hochgerechnet, deshalb bleiben alle darüber.
"""
import json
import os

FULL = [2560, 1440, 5120]
DOCK_WIDE = [2560, 2620, 3300]
DOCK = [2560, 2680, 2800]
INTRO_A = [2560, 2300, 3600]
INTRO_B = [2560, 2500, 3100]

# Lage der Dinge auf dem Bildschirm (5K-Pixel)
NP = (3325, 2770)        # Now Playing im Dock
VOL = (3750, 2770)       # Lautstärke
CLAUDE = (4060, 2770)    # Claude Limits
CRYPTO = (4236, 2770)    # Krypto
FINDER = (886, 2770)
WINDOW = (2560, 1340)    # Studio-Fenster


def k(t, cx, cy, w):
    return [t, cx, cy, w]


def shot(src, at, dur, keys, speed=1.0, ease=None):
    s = {"src": src + ".mov", "at": round(at, 3), "dur": round(dur, 3), "keys": keys}
    if speed != 1.0:
        s["speed"] = speed
    if ease:
        s["ease"] = ease
    return s


def hold(src, at, dur, cam, drift=0.94, speed=1.0, ease=None):
    """Eine Einstellung, die sich ganz leicht hineinschiebt."""
    cx, cy, w = cam
    return shot(src, at, dur, [k(0, cx, cy, w), k(dur, cx, cy, w * drift)], speed, ease)


def move(src, at, dur, a, b, speed=1.0, ease="inout"):
    return shot(src, at, dur, [k(0, *a), k(dur, *b)], speed, ease)


def punch(src, at, dur, a, b, t=0.35, speed=1.0):
    """Schneller, weicher Zoom am Anfang, danach steht die Kamera fast."""
    cx, cy, w = b
    return shot(src, at, dur, [k(0, *a), k(t, *b), k(dur, cx, cy, w * 0.97)], speed, "out")


# Zeiten aus den Szenen von DemoDirector (gemessen an den Aufnahmen vom 16.12.2026)
THEME_T = [2.95 + 0.85 * i for i in range(17)]          # jedes Theme steht kurz vor diesen Zeiten
APPEAR_HIDE = [1.05 + 1.9 * i for i in range(5)]         # Gleiten, Federn, Aufploppen, Schweben, Einblenden
STUDIO_PAGES = [1.2 + 2.65 * i for i in range(5)]        # Desktop, Menüleiste, Ambience, Gadgets, Look
STUDIO_LATE = [15.9, 18.55, 21.2]                        # Hintergrund, Einstellungen, Dock
DESK_HOVER = [1.0 + 1.6 * i for i in range(7)]
AMBIENCE = [1.4 + 3.4 * i for i in range(6)]             # Staub, Schnee, Glut, Glühwürmchen, Wellen, Fische

THEME_CAMS = [[1500, 2700, 2200], [3550, 2700, 2200], DOCK, [2200, 2700, 2400], [3300, 2700, 2400], DOCK_WIDE]


def themes(indices, dur=0.34):
    out = []
    for n, i in enumerate(indices):
        t = THEME_T[i]
        cam = THEME_CAMS[n % len(THEME_CAMS)]
        out.append(hold("themes", t - 0.42, dur, cam, drift=0.95))
    return out


clips = []

# Startseite: alles einmal, schnell geschnitten. Beginnt und endet auf dem ganzen Schreibtisch.
clips.append({"name": "reel", "mbps": 9, "shots": [
    move("desktop", 0.6, 2.8, FULL, [2450, 1520, 4500]),
    move("intro", 0.3, 2.6, [2560, 2250, 3700], [2560, 2500, 3000], ease="out"),
    move("tour", 4.3, 3.0, [1500, 2600, 2500], [2500, 2600, 2400]),
    move("cards", 2.6, 2.8, [3850, 2450, 2800], [4000, 2420, 2300], ease="out"),
    move("studio", STUDIO_PAGES[4] + 0.3, 3.2, [2560, 1360, 3300], [2560, 1340, 2900]),
    move("themes", 5.4, 2.6, [2560, 2660, 3000], [2560, 2680, 2800]),
    move("desktop", 4.0, 2.4, [2450, 1520, 4500], FULL),
]})

# Dock: Reinfahren, Vergrößerung, Widgets, Menü, Umsortieren
clips.append({"name": "dock", "mbps": 6, "shots": [
    move("intro", 0.35, 0.8, INTRO_A, INTRO_B, ease="out"),
    move("tour", 4.3, 1.5, [1300, 2620, 2200], [2700, 2620, 2200], speed=1.6),
    punch("tour", 9.1, 0.7, [3100, 2600, 2800], [NP[0], 2620, 1960]),
    hold("tour", 11.0, 0.55, [VOL[0], 2620, 1960]),
    hold("tour", 13.0, 0.55, [CLAUDE[0] - 100, 2620, 1960]),
    hold("tour", 15.0, 0.55, [CRYPTO[0] - 200, 2620, 1960]),
    punch("menu", 2.0, 1.3, [1500, 2500, 3000], [1250, 2350, 2200], speed=1.5),
    hold("rearrange", 1.2, 1.4, DOCK, speed=1.6, drift=0.96),
    hold("intro", 9.8, 0.5, DOCK_WIDE, drift=1.04),
]})

# Looks: alle 17 Themes nacheinander, dann wieder macOS
clips.append({"name": "looks", "mbps": 7, "shots": [
    *themes(list(range(17)), dur=0.36),
    hold("themes", 17.6, 0.5, DOCK, drift=1.04),
]})

# Einblenden: jede Animation einmal raus und wieder rein
clips.append({"name": "motion", "mbps": 6, "shots": [
    hold("appear", h - 0.05, 0.95, DOCK_WIDE if i % 2 == 0 else DOCK, speed=1.6, drift=0.97)
    for i, h in enumerate(APPEAR_HIDE)
]})

# Karten: Claude, Krypto, Now Playing, dann die Lautstärke ziehen
clips.append({"name": "cards", "mbps": 6, "shots": [
    punch("cards", 2.6, 1.3, [3800, 2560, 3400], [4000, 2430, 2100], t=0.45, speed=1.3),
    punch("cards", 8.1, 1.2, [3950, 2560, 3200], [4120, 2380, 2000], t=0.4, speed=1.3),
    punch("cards", 14.1, 1.3, [3300, 2500, 3400], [3330, 2230, 2300], t=0.45, speed=1.3),
    hold("volume", 2.2, 1.6, [3700, 2680, 2000], speed=2.2),
    move("cards", 18.5, 0.6, [3400, 2400, 2600], DOCK_WIDE, ease="inout"),
]})

# Schreibtisch: ruhiger, nur wenige Schnitte
clips.append({"name": "desk", "mbps": 7, "shots": [
    move("desktop", 0.5, 2.2, FULL, [1500, 1050, 3100]),
    move("deskhover", DESK_HOVER[2] + 0.2, 2.4, [1300, 900, 2600], [1100, 1150, 2200], ease="inout"),
    move("ambience", AMBIENCE[3] + 0.4, 2.4, [3000, 1400, 3000], [3200, 1350, 2500]),
    move("desktop", 5.5, 1.6, [3000, 1500, 3300], FULL),
]})

# Studio: langsam, jede Seite in Ruhe
STUDIO_ALL = STUDIO_PAGES + STUDIO_LATE
studio = []
for i, t in enumerate([STUDIO_ALL[0], STUDIO_ALL[1], STUDIO_ALL[4], STUDIO_ALL[5]]):
    a = [2560, 1360, 3300]
    b = [2600, 1330, 2900]
    studio.append(move("studio", t + 0.2, 2.3 if i != 2 else 3.6, a, b, ease="inout"))
clips.append({"name": "studio", "mbps": 7, "shots": studio})

# Ruhige Fassungen für die Seite „Features“: lange Einstellungen, kaum Schnitte
clips.append({"name": "dock-calm", "mbps": 6, "shots": [
    move("intro", 0.3, 1.6, [2560, 2300, 3600], [2560, 2520, 3200], ease="out"),
    move("tour", 3.2, 4.8, [1500, 2600, 2600], [2700, 2600, 2600]),
    move("tour", 8.6, 7.0, [3300, 2580, 2400], [4000, 2580, 2400]),
]})
clips.append({"name": "looks-calm", "mbps": 6, "shots": [hold("themes", 1.0, 16.8, [2560, 2640, 3200], drift=0.98)]})
clips.append({"name": "motion-calm", "mbps": 5, "shots": [hold("appear", 0.6, 10.0, [2560, 2600, 3600], drift=0.98)]})
clips.append({"name": "cards-calm", "mbps": 5, "shots": [
    hold("cards", 2.0, 4.6, [3900, 2350, 2600], drift=0.97),
    hold("cards", 7.6, 4.8, [3950, 2350, 2600], drift=0.97),
    hold("cards", 13.6, 4.4, [3500, 2200, 2800], drift=0.97),
    hold("volume", 1.6, 4.6, [3600, 2600, 2400], drift=0.97),
]})
clips.append({"name": "desk-calm", "mbps": 5, "shots": [
    move("deskhover", 0.6, 11.0, [1250, 1000, 2500], [1250, 1200, 2500]),
    hold("ambience", 1.2, 20.0, FULL, drift=0.95),
]})
clips.append({"name": "windows-calm", "mbps": 5, "shots": [hold("snap", 0.8, 6.0, FULL, drift=0.98)]})
clips.append({"name": "studio-calm", "mbps": 6, "shots": [hold("studio", 1.0, 21.0, [2560, 1360, 3000], drift=0.97)]})

here = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(here, "edits.json"), "w") as f:
    json.dump({"source": "../../build/captures/v2", "output": "../media", "clips": clips}, f, indent=1)
print(len(clips), "Clips")
