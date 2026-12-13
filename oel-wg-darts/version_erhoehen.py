"""Nach jeder Änderung an index.html ausführen:  python3 oel-wg-darts/version_erhoehen.py

* erhöht die angezeigte Version und den Cache-Namen des Service Workers (Handys laden dann die neue Fassung),
* berechnet die Prüfsummen (sha256) der eingebetteten Skripte für die Content-Security-Policy neu,
* kopiert index.html und sw.js in die Darts-Brücke und baut oel-wg-darts-bridge.zip neu.
Nur Python-Standardbibliothek."""
import base64, hashlib, os, pathlib, re, shutil, time, zipfile

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent
html_path, sw_path = HERE / "index.html", HERE / "sw.js"
html, sw = html_path.read_text(), sw_path.read_text()

stamp, shown = time.strftime("%Y%m%d%H%M%S"), time.strftime("%d.%m.%Y %H:%M")
html = re.sub(r'window\.OELWG_VERSION = "[^"]*"', f'window.OELWG_VERSION = "{shown}"', html, count=1)
sw = re.sub(r"Version \d+", f"Version {stamp}", sw, count=1)
sw = re.sub(r'const CACHE = "oelwg-darts-[^"]*"', f'const CACHE = "oelwg-darts-{stamp}"', sw, count=1)

def sha(code):
    return "'sha256-" + base64.b64encode(hashlib.sha256(code.encode()).digest()).decode() + "'"
hashes = [sha(m) for m in re.findall(r"<script>(.*?)</script>", html, re.S)]
hashes.append(sha("window.OELWG_BRIDGE = true;"))  # setzt die Darts-Brücke auf dem Mac ein
html, n = re.subn(r"script-src 'self'( 'sha256-[^']*')+", "script-src 'self' " + " ".join(hashes), html, count=1)
assert n == 1, "Content-Security-Policy nicht gefunden"

html_path.write_text(html)
sw_path.write_text(sw)

bridge = ROOT / "oel-wg-darts-bridge"
if (bridge / "app").is_dir():
    for f in ("index.html", "sw.js", "manifest.webmanifest"):
        shutil.copy(HERE / f, bridge / "app" / f)
    with zipfile.ZipFile(ROOT / "oel-wg-darts-bridge.zip", "w", zipfile.ZIP_DEFLATED) as z:
        for d, _, files in os.walk(bridge):
            for f in sorted(files):
                if f.endswith(".pyc"):
                    continue
                p = os.path.join(d, f)
                zi = zipfile.ZipInfo.from_file(p, os.path.join("Darts-Bruecke", os.path.relpath(p, bridge)))
                zi.compress_type = zipfile.ZIP_DEFLATED
                with open(p, "rb") as fh:
                    z.writestr(zi, fh.read())
print(f"Version {shown} · Cache oelwg-darts-{stamp} · {len(hashes)} Skript-Prüfsummen")
