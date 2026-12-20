# Saves the episode that is being streamed, in the background. Playback starts straight
# from the web; once the whole file is here the player carries on from it, and from then
# on the connection doesn't matter. A cut is repaired with HTTP Range.
# Python 3.5+ (no f-strings).

import os
import re
import shutil
import threading
import time
import urllib.error
import urllib.request

CHUNK = 64 * 1024
TIMEOUT = 20                  # seconds without data before reconnecting
GIVE_UP = 30 * 60             # seconds without progress before an episode is abandoned
SPARE = 100 * 1024 * 1024     # disk space to leave free

_dir = None
_ua = "Pod8020"
_current = None
_lock = threading.Lock()
_log = []
_log_lock = threading.Lock()


# ---------------------------------------------------------------- log
def note(text):
    line = time.strftime("%d %b %H:%M:%S  ") + str(text)
    with _log_lock:
        _log.append(line)
        del _log[:-200]
        try:
            with open(os.path.join(_dir, "log.txt"), "w", encoding="utf-8") as f:
                f.write("\n".join(_log))
        except (OSError, TypeError):
            pass


def log_text():
    with _log_lock:
        return "\n".join(reversed(_log))


def _watch_sleep():
    """Notes when the phone was suspended (the monotonic clock stops, the real one doesn't)."""
    while True:
        wall, mono = time.time(), time.monotonic()
        time.sleep(5)
        gap = (time.time() - wall) - (time.monotonic() - mono)
        if gap > 5 and _current is not None:
            note("Phone was asleep for %d s" % gap)


# ---------------------------------------------------------------- one episode
class Changed(Exception):
    pass


class Entry:
    """url: the feed's address, final: where its redirects lead.
    done(path) is called when complete, done(None) when it can't be saved; progress(percent) meanwhile."""
    def __init__(self, url, final, path, done, progress):
        self.url = url
        self.final = final or url
        self.path = path
        self.done = done
        self.progress = progress
        self.complete = False
        self.total = 0
        self.pos = 0
        self.ready = False
        self.dead = False
        self.cond = threading.Condition()
        open(path, "wb").close()
        threading.Thread(target=self._run, daemon=True).start()

    def _connect(self, pos):
        last = None
        for url in ([self.final, self.url] if self.final != self.url else [self.url]):
            req = urllib.request.Request(url, headers={
                "User-Agent": _ua, "Accept": "*/*", "Accept-Encoding": "identity", "Range": "bytes=%d-" % pos})
            try:
                r = urllib.request.urlopen(req, timeout=TIMEOUT)
                break
            except urllib.error.HTTPError as e:
                last = e                # a signed address may have expired: ask the feed's one again
        else:
            raise last
        try:
            m = re.match(r"bytes (\d+)-\d+/(\d+)", r.headers.get("Content-Range") or "")
            if r.status == 206 and m:
                start, total = int(m.group(1)), int(m.group(2))
            else:
                start, total = 0, int(r.headers.get("Content-Length") or 0)
            if self.ready and total != self.total:
                raise Changed()
            if start > pos:
                raise IOError("wrong range")
            skip = pos - start          # host without Range: read up to where we were
            while skip > 0:
                d = r.read(min(CHUNK, skip))
                if not d:
                    raise IOError("connection cut")
                skip -= len(d)
        except BaseException:
            r.close()
            raise
        self.final = r.geturl()
        return r, total

    def _first(self, r, total):
        ctype = (r.headers.get("Content-Type") or "").lower()
        free = shutil.disk_usage(os.path.dirname(self.path)).free
        self.total = total
        self.ready = True
        if total <= 0 or total + SPARE > free or ctype.startswith("text/html"):
            note("Not saving this one (no size given or little space left)")
            return False
        note("Saving in the background, %.1f MB" % (total / 1e6))
        return True

    def _run(self):
        fails, good, changes, told = 0, time.monotonic(), 0, 0
        with open(self.path, "r+b") as f:
            while not self.dead:
                r = None
                try:
                    r, total = self._connect(self.pos)
                    if not self.ready and not self._first(r, total):
                        return self._fail()
                    while not self.dead and self.pos < self.total:
                        d = r.read(CHUNK)
                        if not d:
                            raise IOError("connection cut")
                        f.write(d)
                        self.pos += len(d)
                        if time.monotonic() - told > 1:
                            told = time.monotonic()
                            self.progress(100 * self.pos // self.total)
                        if fails:
                            note("Connection is back")
                        fails, good = 0, time.monotonic()
                    break
                except Changed:
                    # Ads put in on the fly: the rest wouldn't fit what we have, so take the new file.
                    changes += 1
                    if changes > 3:
                        note("The host keeps changing the file, not saving it")
                        return self._fail()
                    note("The host sent a different file, starting over")
                    f.seek(0)
                    f.truncate()
                    self.pos, self.ready = 0, False
                except Exception as e:
                    if self.dead:
                        break
                    fails += 1
                    code = e.code if isinstance(e, urllib.error.HTTPError) else 0
                    if fails == 1 or fails % 10 == 0:
                        note("Connection lost at %.1f MB (%s), reconnecting" % (self.pos / 1e6, e))
                    if (not self.ready and 400 <= code < 500) or time.monotonic() - good > GIVE_UP:
                        note("Gave up saving: %s" % e)
                        return self._fail()
                    with self.cond:
                        if not self.dead:
                            self.cond.wait(min(2 ** (fails - 1), 8))
                finally:
                    if r is not None:
                        r.close()
        if not self.dead:
            note("Fully saved")
            self.complete = True
            self.done(self.path)

    def _fail(self):
        if not self.dead:
            self.stop()
            self.done(None)

    def stop(self):
        with self.cond:
            self.dead = True
            self.cond.notify_all()
        try:
            os.remove(self.path)
        except OSError:
            pass


_count = [0]


def setup(folder, user_agent):
    """Call once at start: clears what was left over from last time, keeps the log."""
    global _dir, _ua
    if _dir is not None:
        return
    os.makedirs(folder, exist_ok=True)
    for n in os.listdir(folder):
        if n.startswith("episode-"):
            os.remove(os.path.join(folder, n))
    try:
        with open(os.path.join(folder, "log.txt"), "r", encoding="utf-8") as f:
            _log.extend(f.read().splitlines()[-200:])
    except (OSError, ValueError):
        pass
    _dir, _ua = folder, user_agent
    threading.Thread(target=_watch_sleep, daemon=True).start()


def fetch(url, final, done, progress=lambda percent: None):
    """Saves this episode and forgets the one before."""
    global _current
    if _dir is None:
        return done(None)
    with _lock:
        old = _current
        if old is not None and old.url == url and not old.dead:
            if old.complete:
                done(old.path)
            return
        if old is not None:
            old.stop()
        _count[0] += 1
        _current = Entry(url, final, os.path.join(_dir, "episode-%d" % _count[0]), done, progress)


def stop_current():
    """Drops the saved copy (a downloaded episode plays now)."""
    global _current
    with _lock:
        c, _current = _current, None
    if c is not None:
        c.stop()


def resolve(url):
    """Follows the redirects (podcast links often have 3 to 8) to the real address."""
    req = urllib.request.Request(url, headers={"User-Agent": _ua, "Accept": "*/*", "Range": "bytes=0-"})
    with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
        return r.geturl()
