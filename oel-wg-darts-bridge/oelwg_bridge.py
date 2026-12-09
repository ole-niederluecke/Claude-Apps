#!/usr/bin/env python3
"""
Bierathleten Darts-Brücke
==================
Runs on the Mac next to Autodarts Desktop.

* Serves the Bierathleten Darts Trainer app in your home network
  (on the Mac: http://localhost:8080, on a phone: http://<Mac-IP>:8080).
* Passes the darts that Autodarts detects to the app
  (it reads the Board Manager of Autodarts Desktop at http://localhost:3180).
* Keeps the app's data (players, games, tournaments) in one file on the Mac,
  so the Mac and the phone see the same data.

Start:  double-click "Start Darts-Bruecke.command", or in Terminal:
        python3 oelwg_bridge.py
Stop:   close the Terminal window, or press Ctrl+C.

Options (all optional):
  --port 8080                      port of the app
  --board http://localhost:3180    address of the Autodarts Board Manager
  --data <file>                    where the app's data is stored

Only Python's standard library is used, so nothing has to be installed.
"""
import argparse
import json
import os
import socket
import sys
import threading
import time
import urllib.request
import webbrowser
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
APP_DIR = os.path.join(HERE, "app")
DEFAULT_DATA = os.path.join(os.path.expanduser("~"), "Library", "Application Support", "OelWG Darts", "data.json")

ARGS = None
DATA_LOCK = threading.Lock()

# Last answer of the Board Manager, refreshed in the background so that several
# app windows (Mac and phone) do not each ask the board.
BOARD = {"ok": False, "error": "noch nicht abgefragt", "state": None, "at": 0.0}
BOARD_LOCK = threading.Lock()


def local_ip():
    """The Mac's address in the home network (for the phone)."""
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("192.168.0.1", 80))  # no packet is sent; this only picks the network interface
        return s.getsockname()[0]
    except OSError:
        return "127.0.0.1"
    finally:
        s.close()


def poll_board():
    url = ARGS.board.rstrip("/") + "/api/state"
    while True:
        try:
            with urllib.request.urlopen(url, timeout=2) as r:
                state = json.loads(r.read().decode("utf-8"))
            with BOARD_LOCK:
                BOARD.update(ok=True, error=None, state=state, at=time.time())
        except Exception as e:  # board not running, cameras off, ...
            with BOARD_LOCK:
                BOARD.update(ok=False, error=str(e)[:200], state=None, at=time.time())
            time.sleep(1.0)
            continue
        time.sleep(0.2)


def read_data():
    try:
        with open(ARGS.data, "r", encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        return {}
    except Exception:
        return {}


def write_data(obj):
    os.makedirs(os.path.dirname(ARGS.data), exist_ok=True)
    tmp = ARGS.data + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False)
    os.replace(tmp, ARGS.data)
    # keep one backup per day next to the data file
    day = time.strftime("%Y-%m-%d")
    backup = os.path.join(os.path.dirname(ARGS.data), "backup-" + day + ".json")
    if not os.path.exists(backup):
        with open(backup, "w", encoding="utf-8") as f:
            json.dump(obj, f, ensure_ascii=False)


class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *a, **kw):
        super().__init__(*a, directory=APP_DIR, **kw)

    def log_message(self, fmt, *args):  # keep the Terminal quiet
        pass

    def send_json(self, obj, code=200):
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def end_headers(self):
        if not self.path.startswith("/ad/"):
            self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def do_GET(self):
        path = self.path.split("?", 1)[0]
        if path == "/ad/state":
            with BOARD_LOCK:
                return self.send_json(dict(BOARD))
        if path == "/ad/ping":
            return self.send_json({"bridge": "oelwg", "version": 1, "board": ARGS.board})
        if path == "/ad/data":
            with DATA_LOCK:
                return self.send_json(read_data())
        if path in ("/", "/index.html"):
            # mark the page as served by the bridge, so it talks to it
            with open(os.path.join(APP_DIR, "index.html"), "rb") as f:
                html = f.read().replace(b"<head>", b"<head><script>window.OELWG_BRIDGE = true;</script>", 1)
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(html)))
            self.end_headers()
            self.wfile.write(html)
            return
        return super().do_GET()

    def do_PUT(self):
        path = self.path.split("?", 1)[0]
        if path != "/ad/data":
            return self.send_json({"error": "unbekannt"}, 404)
        n = int(self.headers.get("Content-Length") or 0)
        if n <= 0 or n > 50 * 1024 * 1024:
            return self.send_json({"error": "Größe"}, 400)
        try:
            obj = json.loads(self.rfile.read(n).decode("utf-8"))
            if not isinstance(obj, dict):
                raise ValueError("kein Objekt")
        except Exception as e:
            return self.send_json({"error": str(e)[:200]}, 400)
        with DATA_LOCK:
            write_data(obj)
        return self.send_json({"ok": True})


def main():
    global ARGS
    p = argparse.ArgumentParser(description="Bierathleten Darts-Brücke")
    p.add_argument("--port", type=int, default=8080)
    p.add_argument("--board", default="http://localhost:3180")
    p.add_argument("--data", default=DEFAULT_DATA)
    p.add_argument("--no-browser", action="store_true")
    ARGS = p.parse_args()
    if not os.path.exists(os.path.join(APP_DIR, "index.html")):
        sys.exit("Der Ordner 'app' fehlt neben dieser Datei.")
    threading.Thread(target=poll_board, daemon=True).start()
    try:
        server = ThreadingHTTPServer(("0.0.0.0", ARGS.port), Handler)
    except OSError:
        sys.exit("Port %d ist belegt. Läuft die Brücke schon? Sonst mit --port 8081 starten." % ARGS.port)
    ip = local_ip()
    print("")
    print("  Bierathleten Darts-Brücke läuft")
    print("  ------------------------")
    print("  Auf diesem Mac:   http://localhost:%d" % ARGS.port)
    print("  Auf dem Handy:    http://%s:%d   (gleiches WLAN)" % (ip, ARGS.port))
    print("  Autodarts:        %s" % ARGS.board)
    print("  Daten:            %s" % ARGS.data)
    print("")
    print("  Zum Beenden dieses Fenster schließen oder Ctrl+C drücken.")
    print("")
    if not ARGS.no_browser:
        threading.Timer(1.0, lambda: webbrowser.open("http://localhost:%d" % ARGS.port)).start()
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
