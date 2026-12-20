# Tests python/streamcache.py against a host that misbehaves. Run: python3 test/test_stream.py
import http.server, os, re, socketserver, sys, tempfile, threading, time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "python"))
import streamcache as sc

DATA = os.urandom(6 * 1024 * 1024 + 123)
hits = []


class Host(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass

    def do_GET(self):
        kind = self.path.split("/")[1]
        rng = self.headers.get("Range"); pos = int(re.match(r"bytes=(\d+)", rng).group(1)) if rng else 0
        hits.append((kind, pos))
        n = sum(1 for k, _ in hits if k == kind)
        if kind == "hop":
            left = int(self.path.split("/")[2])
            self.send_response(302); self.send_header("Location", "/hop/%d" % (left - 1) if left else "/good/end")
            self.send_header("Content-Length", "0"); self.end_headers(); return
        if kind == "ads" and n == 1:        # longer file, cut halfway
            self.send_response(206); self.send_header("Content-Type", "audio/mpeg")
            self.send_header("Content-Length", str(len(DATA) + 999)); self.send_header("Content-Range", "bytes 0-%d/%d" % (len(DATA) + 998, len(DATA) + 999))
            self.end_headers(); self.wfile.write(os.urandom(1000000)); return
        if kind == "missing": self.send_error(404); return
        if kind == "outage" and 2 <= n <= 4: self.send_error(503); return
        ranged = kind != "norange"
        if not ranged: pos = 0
        self.send_response(206 if ranged else 200)
        self.send_header("Content-Type", "audio/mpeg")
        if kind != "nosize": self.send_header("Content-Length", str(len(DATA) - pos))
        if ranged and kind != "nosize": self.send_header("Content-Range", "bytes %d-%d/%d" % (pos, len(DATA) - 1, len(DATA)))
        self.end_headers()
        left = {"cuts": 900000, "outage": 2000000, "norange": 4000000 if n == 1 else 1 << 40}.get(kind, 1 << 40)
        try:
            while pos < len(DATA) and left > 0:
                d = DATA[pos:pos + min(65536, left)]
                self.wfile.write(d); pos += len(d); left -= len(d)
                if kind == "slow": time.sleep(0.1)
        except OSError: pass


class S(socketserver.ThreadingMixIn, http.server.HTTPServer): daemon_threads = True


host = S(("127.0.0.1", 0), Host); threading.Thread(target=host.serve_forever, daemon=True).start()
H = "http://127.0.0.1:%d/" % host.server_port
folder = tempfile.mkdtemp()
sc.setup(folder, "test")
bad = 0


def check(ok, what):
    global bad
    print(("PASS " if ok else "FAIL ") + what)
    bad += not ok


def save(kind, final=""):
    """Returns the saved bytes, or None when it decided not to save."""
    ev, out = threading.Event(), []
    sc.fetch(H + kind + "/a.mp3", final, lambda p: (out.append(p), ev.set()))
    e = sc._current
    ev.wait(120)
    return open(out[0], "rb").read() if out and out[0] else None


for kind in ("good", "cuts", "outage", "norange"):
    t = time.time(); d = save(kind)
    check(d == DATA, "%s host: whole episode intact, %d connections, %.1f s" % (kind, sum(1 for k, _ in hits if k == kind), time.time() - t))
check(len(os.listdir(folder)) == 2, "only the latest copy is kept (and the log)")
check(save("good", H + "missing/x") == DATA, "expired address: falls back to the one from the feed")
check(save("ads") == DATA, "host that changes the file: starts over with the new one")
again = []; sc.fetch(H + "ads/a.mp3", "", again.append)
check(len(again) == 1 and os.path.exists(again[0]), "asking again for a saved episode answers at once")
check(save("missing") is None, "missing file: gives up")
check(save("nosize") is None, "host without a size: not saved")
check(sc.resolve(H + "hop/3") == H + "good/end", "redirects are followed")
save("good"); sc.stop_current()
check(not [n for n in os.listdir(folder) if n.startswith("episode-")], "copy removed when no longer needed")
print(sc.log_text())
sys.exit(bad > 0)
