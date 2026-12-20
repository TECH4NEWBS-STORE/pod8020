# Pod8020 backend: runs inside the app through PyOtherSide.
# Podcast search (Apple directory), RSS parsing, subscriptions, playback state
# and episode downloads. Written for Python 3.5+ (no f-strings).

import hashlib
import html
import json
import os
import queue
import re
import shutil
import sys
import threading
import time
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from email.utils import parsedate_tz, mktime_tz

import streamcache

try:
    import pyotherside
except ImportError:  # allows testing outside the app
    class _Stub:
        @staticmethod
        def send(*args):
            print("send", *args)
    pyotherside = _Stub()

UA = "Pod8020/0.1 (Sailfish OS; Commodore Callback 8020)"
HOME = os.path.expanduser("~")
DATA_DIR = os.environ.get("POD8020_DATA") or os.path.join(HOME, ".local/share/org.pod8020/harbour-pod8020")
CACHE_DIR = os.environ.get("POD8020_CACHE") or os.path.join(HOME, ".cache/org.pod8020/harbour-pod8020")
FEED_DIR = os.path.join(DATA_DIR, "feeds")
ART_DIR = os.path.join(CACHE_DIR, "art")

NS = {
    "itunes": "http://www.itunes.com/dtds/podcast-1.0.dtd",
    "content": "http://purl.org/rss/1.0/modules/content/",
    "media": "http://search.yahoo.com/mrss/",
    "atom": "http://www.w3.org/2005/Atom",
}
IT = "{%s}" % NS["itunes"]

DEFAULT_SETTINGS = {
    "country": "us",
    "location": "device",
    "skipBack": 10,
    "skipForward": 30,
    "refreshOnStart": True,
    "deleteWhenPlayed": False,
    "speed": 1.0,
}

_lock = threading.RLock()
_subs = []          # list of podcast dicts
_state = {}         # episode key -> {pos, dur, played, t}
_downloads = {}     # episode key -> episode dict + path
_settings = dict(DEFAULT_SETTINGS)
_loaded = False


# ---------------------------------------------------------------- storage
def _path(name):
    return os.path.join(DATA_DIR, name)


def _read_json(path, default):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def _write_json(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with _lock:
        text = json.dumps(data, ensure_ascii=False)
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def _save_subs():
    _write_json(_path("subscriptions.json"), _subs)


def _save_state():
    _write_json(_path("state.json"), _state)


def _save_downloads():
    _write_json(_path("downloads.json"), _downloads)


def _save_settings():
    _write_json(_path("settings.json"), _settings)


def _load():
    global _subs, _state, _downloads, _loaded
    if _loaded:
        return
    _subs = _read_json(_path("subscriptions.json"), [])
    _state = _read_json(_path("state.json"), {})
    _downloads = _read_json(_path("downloads.json"), {})
    s = _read_json(_path("settings.json"), {})
    _settings.update(s)
    _loaded = True


def init():
    """Everything QML needs at start-up."""
    _load()
    try:
        streamcache.setup(os.path.join(CACHE_DIR, "stream"), UA)
    except OSError as e:
        pyotherside.send("log", "can't save streams: %s" % e)
    return {
        "subscriptions": subscriptions(),
        "state": _state,
        "downloads": downloads(),
        "settings": _settings,
        "locations": locations(),
    }


def stream_resolve(url):
    """Finds the real address in the background; answers with a streamResolved event ("" = failed)."""
    def run():
        try:
            final = streamcache.resolve(iri(url))
        except Exception:
            final = ""
        pyotherside.send("streamResolved", url, final)
    threading.Thread(target=run, daemon=True).start()


def stream_save(url, final):
    """Saves the streaming episode in the background; a streamSaved event says when it's there
    ("" = not possible)."""
    streamcache.fetch(iri(url), iri(final),
                      lambda path: pyotherside.send("streamSaved", url, path or ""),
                      lambda percent: pyotherside.send("streamProgress", url, percent))


def stream_note(text):
    streamcache.note(text)


def stream_log():
    return streamcache.log_text()


def stream_stop():
    streamcache.stop_current()


def set_setting(name, value):
    _load()
    with _lock:
        _settings[name] = value
    _save_settings()
    return _settings


# ---------------------------------------------------------------- helpers
def pid(url):
    return hashlib.sha1(url.strip().encode("utf-8")).hexdigest()[:12]


def ekey(feed_url, guid):
    return hashlib.sha1((feed_url.strip() + "|" + guid).encode("utf-8")).hexdigest()[:16]


def _get(url, limit=40 * 1024 * 1024, timeout=30):
    req = urllib.request.Request(iri(url), headers={"User-Agent": UA, "Accept": "*/*"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        data = r.read(limit + 1)
        if len(data) > limit:
            raise IOError("response too large")
        return data, r.geturl()


def _get_json(url):
    data, _ = _get(url, 8 * 1024 * 1024)
    return json.loads(data.decode("utf-8", "replace"))


_tag_re = re.compile(r"<[^>]+>")
_br_re = re.compile(r"<\s*(br|/p|/div|/li|/h\d)\s*/?\s*>", re.I)
_li_re = re.compile(r"<\s*li[^>]*>", re.I)


def clean_text(s, limit=6000):
    if not s:
        return ""
    s = _br_re.sub("\n", s)
    s = _li_re.sub("\n• ", s)
    s = _tag_re.sub("", s)
    s = html.unescape(s)
    s = s.replace("\r", "").replace("\xa0", " ")
    s = re.sub(r"[ \t]+", " ", s)
    s = re.sub(r"\n\s*\n+", "\n\n", s)
    s = "\n".join(line.strip() for line in s.split("\n")).strip()
    if len(s) > limit:
        s = s[:limit].rstrip() + "…"
    return s


def parse_duration(s):
    if not s:
        return 0
    s = s.strip()
    try:
        if ":" in s:
            secs = 0
            for part in s.split(":"):
                secs = secs * 60 + float(part or 0)
            return int(secs)
        return int(float(s))
    except ValueError:
        return 0


def parse_date(s):
    if not s:
        return 0
    try:
        t = parsedate_tz(s.strip())
        if t:
            return int(mktime_tz(t))
    except (TypeError, ValueError, OverflowError):
        pass
    m = re.match(r"(\d{4})-(\d\d)-(\d\d)(?:[T ](\d\d):(\d\d)(?::(\d\d))?)?", s.strip())
    if m:
        import calendar
        parts = [int(x or 0) for x in m.groups()]
        try:
            return int(calendar.timegm((parts[0], parts[1], parts[2], parts[3], parts[4], parts[5], 0, 0, 0)))
        except (ValueError, OverflowError):
            return 0
    return 0


def _text(el, path):
    if el is None:
        return ""
    x = el.find(path, NS)
    return (x.text or "").strip() if x is not None and x.text else ""


def _bigger_art(url, size=600):
    # Apple artwork URLs end in /100x100bb.jpg and can be asked for any size.
    return re.sub(r"/\d+x\d+bb\.(jpg|png|webp)$", "/%dx%dbb.jpg" % (size, size), url or "")


_bad_amp = re.compile(r"&(?!(?:amp|lt|gt|quot|apos|#\d+|#x[0-9a-fA-F]+);)")


def _parse_xml(data):
    try:
        return ET.fromstring(data)
    except ET.ParseError:
        text = data.decode("utf-8", "replace")
        text = re.sub(r"^\s*<\?xml[^>]*\?>", "", text)
        text = _bad_amp.sub("&amp;", text)
        text = re.sub(r"[\x00-\x08\x0b\x0c\x0e-\x1f]", "", text)
        return ET.fromstring(text.encode("utf-8"))


# ---------------------------------------------------------------- feeds
def parse_feed(data, feed_url):
    root = _parse_xml(data)
    ch = root.find("channel")
    if ch is None:
        if root.tag.endswith("feed"):
            return _parse_atom(root, feed_url)
        raise ValueError("not a podcast feed")
    pod_id = pid(feed_url)
    image = ""
    it_img = ch.find(IT + "image")
    if it_img is not None:
        image = it_img.get("href", "")
    if not image:
        image = _text(ch, "image/url")
    title = _text(ch, "title") or feed_url
    pod = {
        "id": pod_id,
        "url": feed_url,
        "title": clean_text(title, 300),
        "author": clean_text(_text(ch, "itunes:author") or _text(ch, "managingEditor"), 200),
        "image": image,
        "desc": clean_text(_text(ch, "description") or _text(ch, "itunes:summary"), 3000),
        "link": _text(ch, "link"),
    }
    eps = []
    seen = set()
    for item in ch.findall("item"):
        enc = item.find("enclosure")
        url = enc.get("url", "") if enc is not None else ""
        mtype = enc.get("type", "") if enc is not None else ""
        if not url:
            mc = item.find("media:content", NS)
            if mc is not None:
                url, mtype = mc.get("url", ""), mc.get("type", "")
        if not url:
            continue
        if mtype and not (mtype.startswith("audio") or mtype.startswith("video")
                          or "mpeg" in mtype or "octet" in mtype):
            continue
        guid = _text(item, "guid") or url
        key = ekey(feed_url, guid)
        if key in seen:
            continue
        seen.add(key)
        eimg = ""
        ei = item.find(IT + "image")
        if ei is not None:
            eimg = ei.get("href", "")
        size = 0
        try:
            size = int(enc.get("length", "0") or 0) if enc is not None else 0
        except ValueError:
            size = 0
        desc = _text(item, "content:encoded") or _text(item, "description") or _text(item, "itunes:summary")
        eps.append({
            "key": key,
            "podcastId": pod_id,
            "podcastTitle": pod["title"],
            "feedUrl": feed_url,
            "title": clean_text(_text(item, "title"), 300) or "Untitled",
            "date": parse_date(_text(item, "pubDate")),
            "duration": parse_duration(_text(item, "itunes:duration")),
            "url": url,
            "type": mtype,
            "size": size,
            "desc": clean_text(desc),
            "image": eimg,
        })
    eps.sort(key=lambda e: e["date"], reverse=True)
    return pod, eps


def _parse_atom(root, feed_url):
    A = "{%s}" % NS["atom"]
    pod_id = pid(feed_url)
    title = (root.findtext(A + "title") or feed_url).strip()
    pod = {"id": pod_id, "url": feed_url, "title": clean_text(title, 300),
           "author": clean_text(root.findtext(A + "author/" + A + "name") or "", 200),
           "image": (root.findtext(A + "logo") or root.findtext(A + "icon") or "").strip(),
           "desc": clean_text(root.findtext(A + "subtitle") or "", 3000), "link": ""}
    eps = []
    for e in root.findall(A + "entry"):
        url, mtype, size = "", "", 0
        for l in e.findall(A + "link"):
            if l.get("rel") == "enclosure":
                url, mtype = l.get("href", ""), l.get("type", "")
                try:
                    size = int(l.get("length", "0") or 0)
                except ValueError:
                    size = 0
                break
        if not url:
            continue
        guid = (e.findtext(A + "id") or url).strip()
        eps.append({"key": ekey(feed_url, guid), "podcastId": pod_id, "podcastTitle": pod["title"],
                    "feedUrl": feed_url, "title": clean_text(e.findtext(A + "title") or "", 300) or "Untitled",
                    "date": parse_date(e.findtext(A + "published") or e.findtext(A + "updated") or ""),
                    "duration": 0, "url": url, "type": mtype, "size": size,
                    "desc": clean_text(e.findtext(A + "summary") or e.findtext(A + "content") or ""),
                    "image": ""})
    eps.sort(key=lambda x: x["date"], reverse=True)
    return pod, eps


def _feed_file(pod_id):
    return os.path.join(FEED_DIR, pod_id + ".json")


def cached_feed(url):
    """Podcast + episodes from the on-phone cache (or None)."""
    _load()
    d = _read_json(_feed_file(pid(url)), None)
    if not d:
        return None
    return _decorate(d)


def _decorate(d):
    sub = _sub(d["podcast"]["id"])
    if sub:
        d["podcast"]["art"] = sub.get("art", "")
        d["podcast"]["subscribed"] = True
    else:
        d["podcast"]["subscribed"] = False
    return d


def fetch_feed(url, extra=None):
    """Download and parse a feed, update the cache. Returns {podcast, episodes, newKeys}."""
    _load()
    url = url.strip()
    data, final = _get(url)
    pod, eps = parse_feed(data, url)
    if extra:
        # keep nicer directory artwork if the search result had it
        for k in ("artwork", "genre"):
            if extra.get(k):
                pod[k] = extra[k]
    old = _read_json(_feed_file(pod["id"]), None)
    old_keys = set(e["key"] for e in old["episodes"]) if old else set()
    new_keys = [e["key"] for e in eps if e["key"] not in old_keys] if old else []
    if old and old.get("podcast", {}).get("artwork") and not pod.get("artwork"):
        pod["artwork"] = old["podcast"]["artwork"]
    d = {"podcast": pod, "episodes": eps, "fetched": int(time.time())}
    sub = _sub(pod["id"])
    if sub or old:
        _write_json(_feed_file(pod["id"]), d)
    if sub:
        with _lock:
            sub["title"] = pod["title"] or sub["title"]
            sub["author"] = pod["author"] or sub.get("author", "")
            sub["image"] = pod["image"] or sub.get("image", "")
            sub["lastRefresh"] = int(time.time())
            sub["latest"] = eps[0]["date"] if eps else 0
            sub["episodeCount"] = len(eps)
            if new_keys:
                sub["newCount"] = sub.get("newCount", 0) + len(new_keys)
        _save_subs()
        if not sub.get("art") or not os.path.exists(sub.get("art", "")):
            _cache_art(sub)
    d = _decorate(d)
    d["newKeys"] = new_keys
    return d


# ---------------------------------------------------------------- directory
def search(term, country=None):
    term = (term or "").strip()
    if not term:
        return []
    if re.match(r"^(https?|feed)://", term, re.I) or (term.startswith("www.") and "/" in term):
        url = re.sub(r"^feed://", "https://", term, flags=re.I)
        if not url.lower().startswith("http"):
            url = "https://" + url
        d = fetch_feed(url)
        p = d["podcast"]
        return [{"url": url, "title": p["title"], "author": p["author"], "artwork": p["image"],
                 "genre": "RSS feed", "count": len(d["episodes"])}]
    cc = country or _settings.get("country", "us")
    q = urllib.parse.urlencode({"media": "podcast", "entity": "podcast", "limit": 50,
                                "term": term, "country": cc})
    res = _get_json("https://itunes.apple.com/search?" + q)
    return _directory_items(res.get("results", []))


def _directory_items(results):
    out = []
    for r in results:
        if not r.get("feedUrl"):
            continue
        out.append({
            "url": r["feedUrl"],
            "title": r.get("collectionName") or r.get("trackName") or "",
            "author": r.get("artistName", ""),
            "artwork": r.get("artworkUrl600") or _bigger_art(r.get("artworkUrl100", "")),
            "genre": r.get("primaryGenreName", ""),
            "count": r.get("trackCount", 0),
        })
    return out


def top(country=None, limit=50):
    cc = country or _settings.get("country", "us")
    ids = []
    try:
        d = _get_json("https://rss.marketingtools.apple.com/api/v2/%s/podcasts/top/%d/podcasts.json" % (cc, limit))
        ids = [r["id"] for r in d.get("feed", {}).get("results", []) if r.get("id")]
    except Exception:
        d = _get_json("https://itunes.apple.com/%s/rss/toppodcasts/limit=%d/json" % (cc, limit))
        for e in d.get("feed", {}).get("entry", []):
            i = e.get("id", {}).get("attributes", {}).get("im:id")
            if i:
                ids.append(i)
    if not ids:
        return []
    res = _get_json("https://itunes.apple.com/lookup?" + urllib.parse.urlencode(
        {"id": ",".join(ids), "entity": "podcast", "country": cc}))
    items = _directory_items(res.get("results", []))
    order = {}
    for r in res.get("results", []):
        if r.get("feedUrl"):
            order[r["feedUrl"]] = ids.index(str(r.get("collectionId"))) if str(r.get("collectionId")) in ids else 999
    items.sort(key=lambda x: order.get(x["url"], 999))
    return items


# ---------------------------------------------------------------- subscriptions
def _sub(pod_id):
    for s in _subs:
        if s["id"] == pod_id:
            return s
    return None


def subscriptions():
    _load()
    with _lock:
        out = [dict(s) for s in _subs]
    for s in out:
        if s.get("art") and not os.path.exists(s["art"]):
            s["art"] = ""
    out.sort(key=lambda s: re.sub(r"^(the|a)\s+", "", s.get("title", "").lower()))
    return out


def _cache_art(sub):
    src = sub.get("artwork") or sub.get("image")
    if not src:
        return ""
    os.makedirs(ART_DIR, exist_ok=True)
    path = os.path.join(ART_DIR, sub["id"] + ".img")
    try:
        data, _ = _get(src, 12 * 1024 * 1024, 30)
        with open(path, "wb") as f:
            f.write(data)
        with _lock:
            sub["art"] = path
        _save_subs()
        return path
    except Exception:
        return ""


def subscribe(info):
    """info: {url, title, author, artwork}. Fetches the feed so episodes are cached."""
    _load()
    url = info["url"].strip()
    p = pid(url)
    if not _sub(p):
        s = {"id": p, "url": url, "title": info.get("title") or url, "author": info.get("author", ""),
             "artwork": info.get("artwork", ""), "image": "", "art": "", "added": int(time.time()),
             "newCount": 0, "lastRefresh": 0, "latest": 0, "episodeCount": 0}
        with _lock:
            _subs.append(s)
        _save_subs()
    try:
        d = fetch_feed(url, {"artwork": info.get("artwork", "")})
        _write_json(_feed_file(p), {"podcast": d["podcast"], "episodes": d["episodes"], "fetched": int(time.time())})
    except Exception as e:
        pyotherside.send("log", "subscribe fetch failed: %s" % e)
    s = _sub(p)
    if s and not s.get("art"):
        _cache_art(s)
    return subscriptions()


def unsubscribe(pod_id):
    _load()
    global _subs
    with _lock:
        _subs = [s for s in _subs if s["id"] != pod_id]
    _save_subs()
    try:
        os.remove(_feed_file(pod_id))
    except OSError:
        pass
    try:
        os.remove(os.path.join(ART_DIR, pod_id + ".img"))
    except OSError:
        pass
    return subscriptions()


def mark_seen(pod_id):
    _load()
    s = _sub(pod_id)
    if s and s.get("newCount"):
        with _lock:
            s["newCount"] = 0
        _save_subs()
    return True


_refreshing = threading.Event()


def refresh_all():
    """Refresh every subscription in a background thread; reports with signals."""
    _load()
    if _refreshing.is_set():
        return False
    _refreshing.set()
    threading.Thread(target=_refresh_worker, daemon=True).start()
    return True


def _refresh_worker():
    total_new = 0
    errors = 0
    try:
        subs = list(_subs)
        for i, s in enumerate(subs):
            pyotherside.send("refreshProgress", i, len(subs), s.get("title", ""))
            try:
                d = fetch_feed(s["url"])
                n = len(d["newKeys"])
                total_new += n
                pyotherside.send("feedUpdated", s["id"], n)
            except Exception as e:
                errors += 1
                pyotherside.send("log", "refresh %s failed: %s" % (s.get("url"), e))
    finally:
        _refreshing.clear()
        pyotherside.send("refreshDone", total_new, errors, subscriptions())


def latest(limit=150):
    """Newest episodes across all subscriptions."""
    _load()
    eps = []
    for s in list(_subs):
        d = _read_json(_feed_file(s["id"]), None)
        if d:
            eps.extend(d["episodes"][:40])
    eps.sort(key=lambda e: e["date"], reverse=True)
    return eps[:limit]


def episodes_by_keys(keys):
    """Look up full episode records (used for the in-progress list)."""
    _load()
    want = set(keys)
    out = {}
    for k in keys:
        if k in _downloads:
            out[k] = _downloads[k]
    for s in list(_subs):
        if len(out) == len(want):
            break
        d = _read_json(_feed_file(s["id"]), None)
        if not d:
            continue
        for e in d["episodes"]:
            if e["key"] in want and e["key"] not in out:
                out[e["key"]] = e
    return [out[k] for k in keys if k in out]


# ---------------------------------------------------------------- playback state
_dirty_state = [0.0]


def set_position(key, pos, dur, episode=None):
    _load()
    with _lock:
        st = _state.setdefault(key, {})
        st["pos"] = int(pos)
        if dur:
            st["dur"] = int(dur)
        st["t"] = int(time.time())
        if episode:
            st["ep"] = _slim(episode)
        if dur and pos >= dur - 20 and dur > 60:
            st["played"] = True
    now = time.time()
    if now - _dirty_state[0] > 5:
        _dirty_state[0] = now
        _save_state()
    return True


def set_played(key, played, episode=None):
    _load()
    with _lock:
        st = _state.setdefault(key, {})
        st["played"] = bool(played)
        st["t"] = int(time.time())
        if played:
            st["pos"] = 0
        if episode:
            st["ep"] = _slim(episode)
    _save_state()
    removed = False
    if played and _settings.get("deleteWhenPlayed") and key in _downloads:
        delete_download(key)
        removed = True
    return {"state": _state.get(key), "removed": removed}


def flush():
    _save_state()
    return True


def _slim(e):
    return {k: e.get(k) for k in ("key", "podcastId", "podcastTitle", "feedUrl", "title", "date",
                                  "duration", "url", "type", "size", "image") if k in e}


# ---------------------------------------------------------------- downloads
def locations():
    locs = []
    music = os.environ.get("POD8020_MUSIC") or os.path.join(HOME, "Music")
    locs.append({"id": "device", "label": "Phone (Music/Pod8020)", "path": os.path.join(music, "Pod8020")})
    user = os.path.basename(HOME) or "defaultuser"
    seen = set()
    for base in ("/run/media/" + user, "/media/sdcard"):
        try:
            names = sorted(os.listdir(base))
        except OSError:
            continue
        for name in names:
            p = os.path.realpath(os.path.join(base, name))
            if p in seen or not os.path.isdir(p):
                continue
            seen.add(p)
            locs.append({"id": "sd:" + name, "label": "SD card (%s)" % name,
                         "path": os.path.join(p, "Podcasts")})
    return locs


def _download_root():
    want = _settings.get("location", "device")
    for l in locations():
        if l["id"] == want:
            try:
                os.makedirs(l["path"], exist_ok=True)
                if os.access(l["path"], os.W_OK):
                    return l["path"]
            except OSError:
                pass
    # Fallback that is always writable, even inside the sandbox.
    p = os.path.join(DATA_DIR, "episodes")
    os.makedirs(p, exist_ok=True)
    return p


_bad = re.compile(r'[\\/:*?"<>|#\x00-\x1f]')


def safe(name, fallback="Untitled"):
    name = str(name or "").replace("\u2019", "'").replace("\u2018", "'").replace("\u201c", "").replace("\u201d", "")
    name = _bad.sub("_", name).strip().strip(".")
    name = re.sub(r"\s+", " ", name)
    enc = sys.getfilesystemencoding() or "utf-8"
    try:
        name.encode(enc)
    except UnicodeEncodeError:
        name = name.encode(enc, "ignore").decode(enc)
    return name[:90].rstrip() or fallback


def iri(url):
    """Percent-encode any non-ASCII characters so urllib accepts the link."""
    return urllib.parse.quote(url, safe=":/?#[]@!$&'()*+,;=%~")


def _ext(url, mtype):
    path = urllib.parse.urlparse(url).path
    m = re.search(r"\.(mp3|m4a|mp4|aac|ogg|oga|opus|wav|flac|m4b|webm)$", path, re.I)
    if m:
        return m.group(1).lower()
    return {"audio/mpeg": "mp3", "audio/mp3": "mp3", "audio/x-m4a": "m4a", "audio/mp4": "m4a",
            "audio/aac": "aac", "audio/ogg": "ogg", "audio/opus": "opus",
            "video/mp4": "mp4"}.get((mtype or "").lower(), "mp3")


def downloads():
    _load()
    out = []
    with _lock:
        items = list(_downloads.values())
    for e in items:
        if os.path.exists(e.get("path", "")):
            out.append(e)
    out.sort(key=lambda e: e.get("date", 0), reverse=True)
    return out


_jobs = queue.Queue()
_active = {}        # key -> episode (queued or running)
_cancel = set()
_worker = [None]


def download(ep):
    _load()
    key = ep["key"]
    if key in _downloads and os.path.exists(_downloads[key].get("path", "")):
        return {"ok": True, "already": True}
    if key in _active:
        return {"ok": True, "queued": True}
    _cancel.discard(key)
    _active[key] = ep
    _jobs.put(ep)
    if _worker[0] is None or not _worker[0].is_alive():
        _worker[0] = threading.Thread(target=_dl_loop, daemon=True)
        _worker[0].start()
    return {"ok": True}


def cancel_download(key):
    if key in _active:
        _cancel.add(key)
    return True


def _dl_loop():
    while True:
        ep = _jobs.get()
        key = ep["key"]
        try:
            if key in _cancel:
                pyotherside.send("dlDone", key, False, "Cancelled", None)
                continue
            path = _fetch_episode(ep)
            entry = _slim(ep)
            entry["desc"] = (ep.get("desc") or "")[:6000]
            entry["path"] = path
            entry["savedAt"] = int(time.time())
            with _lock:
                _downloads[key] = entry
            _save_downloads()
            pyotherside.send("dlDone", key, True, "", entry)
        except Exception as e:
            pyotherside.send("dlDone", key, False, "Cancelled" if key in _cancel else str(e), None)
        finally:
            _active.pop(key, None)
            _cancel.discard(key)


def _fetch_episode(ep):
    key = ep["key"]
    folder = os.path.join(_download_root(), safe(ep.get("podcastTitle"), "Podcast"))
    os.makedirs(folder, exist_ok=True)
    day = time.strftime("%Y-%m-%d", time.localtime(ep.get("date") or time.time()))
    name = "%s %s.%s" % (day, safe(ep.get("title")), _ext(ep["url"], ep.get("type")))
    path = os.path.join(folder, name)
    tmp = path + ".part"
    req = urllib.request.Request(iri(ep["url"]), headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as r:
        total = int(r.headers.get("Content-Length") or 0) or int(ep.get("size") or 0)
        ctype = (r.headers.get("Content-Type") or "").lower()
        if ctype.startswith("text/html"):
            raise IOError("server sent a web page, not audio")
        done = 0
        last = 0.0
        pyotherside.send("dlProgress", key, 0, total)
        with open(tmp, "wb") as f:
            while True:
                if key in _cancel:
                    break
                chunk = r.read(128 * 1024)
                if not chunk:
                    break
                f.write(chunk)
                done += len(chunk)
                now = time.time()
                if now - last > 0.5:
                    last = now
                    pyotherside.send("dlProgress", key, done, total)
    if key in _cancel:
        try:
            os.remove(tmp)
        except OSError:
            pass
        raise IOError("Cancelled")
    if done == 0:
        os.remove(tmp)
        raise IOError("empty file")
    os.replace(tmp, path)
    return path


def delete_download(key):
    _load()
    with _lock:
        e = _downloads.pop(key, None)
    if e:
        p = e.get("path", "")
        try:
            if os.path.exists(p):
                os.remove(p)
            d = os.path.dirname(p)
            if os.path.isdir(d) and not os.listdir(d):
                os.rmdir(d)
        except OSError:
            pass
        _save_downloads()
    return bool(e)


def storage_info():
    root = _download_root()
    used = 0
    for e in downloads():
        try:
            used += os.path.getsize(e["path"])
        except OSError:
            pass
    try:
        st = os.statvfs(root)
        free = st.f_bavail * st.f_frsize
    except OSError:
        free = 0
    return {"root": root, "used": used, "free": free}


# ---------------------------------------------------------------- QML entry point
def _friendly(e):
    import socket
    import urllib.error
    if isinstance(e, urllib.error.HTTPError):
        return "Server said %d %s" % (e.code, e.reason or "")
    if isinstance(e, urllib.error.URLError):
        r = e.reason
        if isinstance(r, socket.timeout):
            return "Timed out - check your connection"
        if isinstance(r, socket.gaierror):
            return "No internet connection"
        return "Network error: %s" % r
    if isinstance(e, socket.timeout):
        return "Timed out - check your connection"
    if isinstance(e, ET.ParseError):
        return "This feed could not be read"
    return str(e) or e.__class__.__name__


def api(name, args):
    """Every QML call goes through here so errors come back as data."""
    fn = globals().get(name)
    if name.startswith("_") or not callable(fn):
        return {"ok": False, "error": "unknown call " + name}
    try:
        return {"ok": True, "result": fn(*(args or []))}
    except Exception as e:
        return {"ok": False, "error": _friendly(e)}
