#!/usr/bin/env python3
"""Zeigt die Website lokal, mit denselben kurzen Adressen wie auf tact.my.

    python3 tools/ansehen.py          # http://localhost:4173
"""
import functools
import http.server
import os
import re

SITE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


class Seiten(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def do_GET(self):
        weg, _, rest = self.path.partition("?")
        kurz = re.sub(r"(/index)?\.html$", "", weg).rstrip("/") or "/"
        if kurz != weg:                              # wie cleanUrls und trailingSlash in vercel.json
            self.send_response(308)
            self.send_header("Location", kurz)
            self.end_headers()
            return
        for datei in (weg, weg + ".html", weg.rstrip("/") + "/index.html"):
            if os.path.isfile(self.translate_path(datei)):
                self.path = datei
                break
        try:
            self.teil() if self.headers.get("Range") else super().do_GET()
        except (BrokenPipeError, ConnectionResetError):
            pass

    def teil(self):
        """Ausschnitte für Videos; ohne sie kann der Browser nicht springen."""
        pfad = self.translate_path(self.path)
        bereich = re.match(r"bytes=(\d*)-(\d*)", self.headers["Range"])
        if not bereich or not os.path.isfile(pfad):
            return super().do_GET()
        ganz = os.path.getsize(pfad)
        von = int(bereich[1] or 0)
        bis = min(int(bereich[2]) if bereich[2] else ganz - 1, ganz - 1)
        self.send_response(206)
        self.send_header("Content-Type", self.guess_type(pfad))
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Range", f"bytes {von}-{bis}/{ganz}")
        self.send_header("Content-Length", str(bis - von + 1))
        self.end_headers()
        with open(pfad, "rb") as f:
            f.seek(von)
            offen = bis - von + 1
            while offen > 0:
                stueck = f.read(min(1 << 18, offen))
                self.wfile.write(stueck)
                offen -= len(stueck)


class Server(http.server.ThreadingHTTPServer):
    request_queue_size = 128
    daemon_threads = True


if __name__ == "__main__":
    print("http://localhost:4173")
    Server(("127.0.0.1", 4173), functools.partial(Seiten, directory=SITE)).serve_forever()
