"""Kamera und Schnitt für die Website-Clips.

Eine Einstellung nennt nur Ziele: „ab Sekunde 1,2 hierhin, so nah“, oder „folge dem Zeiger“.
Dazwischen fährt eine gedämpfte Feder: Sie läuft weich an, trägt etwas Schwung und kommt ohne
Ruck zum Stehen. Kein Weg ist linear, und keine zwei Fahrten sind gleich lang.

Übergänge liegen über dem Schnitt: Die alte Einstellung beschleunigt, die neue übernimmt
genau dieses Tempo und bremst. Der Schnitt selbst verschwindet in der Bewegungsunschärfe.

Alle Orte in Punkten des aufgenommenen Bildschirms (2560 × 1440, oben links 0,0).
"""
import json
import math
import os

FPS = 60
SHUTTER = 0.62          # Anteil des Bildes, den der Verschluss offen steht
BILD = (2560, 1440)
PX = 2                  # Aufnahme in doppelter Auflösung


class Aufnahme:
    """Eine Aufnahme mit den Notizen, die Tact dabei gemacht hat."""

    def __init__(self, folder, name):
        self.name = name
        first = json.load(open(os.path.join(folder, name + ".start.json")))["first"]
        log = json.load(open(os.path.join(folder, name + ".json")))
        self.events = [dict(e, t=e["t"] - first) for e in log["events"]]
        self.pointer = [(p[0] - first, p[1], p[2]) for p in log["pointer"]]

    def t(self, name, nth=0):
        hits = [e["t"] for e in self.events if e["name"] == name]
        return hits[nth]

    def hat(self, name):
        return any(e["name"] == name for e in self.events)

    def rect(self, name):
        return next(e["rect"] for e in self.events if e["name"] == name and "rect" in e)

    def mouse(self, t):
        p = self.pointer
        lo, hi = 0, len(p) - 1
        if t <= p[0][0]:
            return p[0][1:]
        if t >= p[-1][0]:
            return p[-1][1:]
        while hi - lo > 1:
            m = (lo + hi) // 2
            if p[m][0] <= t:
                lo = m
            else:
                hi = m
        a, b = p[lo], p[hi]
        k = (t - a[0]) / max(1e-6, b[0] - a[0])
        return a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k


def smooth(u):
    u = min(1, max(0, u))
    return u * u * u * (u * (6 * u - 15) + 10)


class Einstellung:
    """src ab Sekunde `at`, `dur` lang (im fertigen Film), `speed` schneller.

    ziele: Liste von (Sekunde, x, y, Breite[, Drehung in Grad]); x oder y dürfen eine Funktion
    der Aufnahmezeit sein. feder: Eigenfrequenz; klein ist träge, groß ist flink.
    """

    def __init__(self, src, at, dur, ziele, speed=1.0, feder=3.2, drift=0.0, start=None):
        self.src, self.at, self.dur, self.speed = src, at, dur, speed
        self.ziele, self.feder, self.drift, self.start = ziele, feder, drift, start
        self.ratio = 16 / 9

    def ziel(self, t):
        z = self.ziele[0]
        for k in self.ziele:
            if k[0] <= t:
                z = k
        src_t = self.at + t * self.speed
        x = z[1](src_t) if callable(z[1]) else z[1]
        y = z[2](src_t) if callable(z[2]) else z[2]
        rot = z[4] if len(z) > 4 else 0
        return [x, y, math.log(z[3]), math.radians(rot)]

    def bahn(self, vor, nach):
        """Kamera an jedem Viertelbild von -vor bis dur+nach (Sekunden)."""
        sub = 4
        dt = 1 / (FPS * sub)
        n0, n1 = -int(round(vor * FPS)) * sub, int(round((self.dur + nach) * FPS)) * sub
        s = list(self.start_wert())
        v = [0.0] * 4
        out = {}
        w = self.feder * 1.0
        for i in range(n0, n1 + sub + 1):
            t = i * dt
            z = self.ziel(max(0, min(t, self.dur + nach)))
            for k in range(4):
                a = w * w * (z[k] - s[k]) - 2 * w * v[k]
                v[k] += a * dt
                s[k] += v[k] * dt
            z2 = s[2] + math.log(1 - self.drift * (t / max(self.dur, .1))) if self.drift else s[2]
            out[i] = (s[0], s[1], math.exp(z2), s[3])
        self._bahn, self._sub = out, sub

    def start_wert(self):
        if self.start:
            x, y, b = self.start[:3]
            return [x, y, math.log(b), math.radians(self.start[3]) if len(self.start) > 3 else 0]
        return self.ziel(0)

    def kamera(self, t):
        f = t * FPS * self._sub
        i = math.floor(f)
        k = f - i
        keys = self._bahn
        lo, hi = min(keys), max(keys)
        a, b = keys[min(hi, max(lo, i))], keys[min(hi, max(lo, i + 1))]
        x, y, w, r = [a[j] + (b[j] - a[j]) * k for j in range(4)]
        # In Ruhe bleibt die Kamera im Bild; nur die Übergänge dürfen über den Rand.
        w = min(w, BILD[0], BILD[1] * self.ratio)
        h = w / self.ratio
        return [min(BILD[0] - w / 2, max(w / 2, x)), min(BILD[1] - h / 2, max(h / 2, y)), w, r]


# ---------- Übergänge ----------
# Jeder liefert für die alte (seite -1) und die neue Einstellung (seite +1) den Versatz der Kamera
# in Bildbreiten, einen Faktor für die Breite und eine Drehung; u läuft vom Rand (0) zum Schnitt (1).

def schwenk(dx, dy, weit=1.15, dreh=0.0):
    def f(seite, u):
        e = u ** 3.2
        return dx * weit * e * -seite, dy * weit * e * -seite, 1.0, math.radians(dreh) * e * -seite
    return f


def hinein(staerke=0.62):
    def f(seite, u):
        e = u ** 2.6
        return 0, 0, (1 - staerke * e) if seite < 0 else (1 + staerke * 1.5 * e), 0
    return f


def hinaus(staerke=0.62):
    def f(seite, u):
        e = u ** 2.6
        return 0, 0, (1 + staerke * 1.5 * e) if seite < 0 else (1 - staerke * e), 0
    return f


BLENDE = "blende"


class Schnitt:
    """art: Übergang, dauer: Sekunden auf jeder Seite des Schnitts."""

    def __init__(self, art, dauer=0.30):
        self.art, self.dauer = art, dauer


def clip(name, teile, loop=None, ratio=16 / 9):
    """teile: Einstellung, Schnitt, Einstellung, …; loop: Schnitt vom Ende zurück zum Anfang."""
    shots = teile[0::2]
    cuts = teile[1::2]
    n = len(shots)
    assert len(cuts) == n - 1, name
    before = [loop] + cuts          # Schnitt vor Einstellung i
    after = cuts + [loop]
    sources = []
    for s in shots:
        s.ratio = ratio
        if s.src.name not in sources:
            sources.append(s.src.name)
    for i, s in enumerate(shots):
        vor = before[i].dauer if before[i] and before[i].art == BLENDE else 0
        nach = after[i].dauer if after[i] and after[i].art == BLENDE else 0
        s.bahn(vor, nach)

    def layer(i, t, o):
        s = shots[i]

        def cam(tt):
            x, y, w, r = s.kamera(tt)
            for cut, seite, rest in ((before[i], 1, tt), (after[i], -1, s.dur - tt)):
                if cut and cut.art != BLENDE and rest < cut.dauer:
                    u = 1 - max(0, rest) / cut.dauer
                    dx, dy, fw, fr = cut.art(seite, u)
                    x += dx * w
                    y += dy * w
                    w *= fw
                    r += fr
            return [round(x * PX, 2), round(y * PX, 2), round(w * PX, 2), round(r, 5)]
        a = cam(t)
        # Der Verschluss schließt vor dem Schnitt, sonst springt die Unschärfe in die nächste Einstellung.
        b = cam(t + SHUTTER / FPS)
        return {"s": sources.index(s.src.name), "t": round(s.at + t * s.speed, 4), "a": a, "b": b, "o": round(o, 4)}

    frames = []
    for i, s in enumerate(shots):
        for k in range(int(round(s.dur * FPS))):
            t = k / FPS
            ls = [layer(i, t, 1)]
            c = after[i]
            if c and c.art == BLENDE and s.dur - t < c.dauer:
                u = smooth(1 - (s.dur - t + c.dauer) / (2 * c.dauer))
                ls.append(layer((i + 1) % n, t - s.dur, u))
            c = before[i]
            if c and c.art == BLENDE and t < c.dauer:
                u = smooth((t + c.dauer) / (2 * c.dauer))
                ls = [layer((i - 1) % n, shots[i - 1].dur + t, 1), dict(ls[0], o=round(u, 4))]
            frames.append(ls)
    # Die Datei beginnt erst nach dem Übergang am Schleifenpunkt, sonst wäre das erste Bild verwischt.
    k = int(round(loop.dauer * FPS)) if loop else 0
    frames = frames[k:] + frames[:k]
    return {"name": name, "sources": sources, "fps": FPS, "frames": frames, "ratio": ratio}
