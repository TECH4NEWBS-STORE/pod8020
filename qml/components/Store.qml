pragma Singleton
import QtQuick 2.0

// App state + bridge to python/pod8020.py (search, feeds, subscriptions, downloads).
Item {
    id: store

    property bool ready: false
    property string problem: bridge.status === Loader.Error
        ? qsTr("Podcasts needs PyOtherSide. Install it with: devel-su pkcon install pyotherside-qml-plugin-python3-qt5")
        : ""
    property var subs: []
    property var positions: ({})     // episode key -> {pos, dur, played, t, ep}
    property var saved: ({})         // episode key -> downloaded episode (with path)
    property var jobs: ({})          // episode key -> {done, total, title}
    property var settings: ({ country: "us", location: "device", skipBack: 10, skipForward: 30,
                              refreshOnStart: true, deleteWhenPlayed: false, speed: 1.0 })
    property var locations: []
    property bool refreshing: false
    property string refreshText: ""
    property int revision: 0         // bumps whenever episode status may have changed

    signal message(string text)
    signal subscriptionsUpdated()
    signal streamSaved(string url, string path)     // the streaming episode is completely on the phone ("" = can't be saved)
    signal streamProgress(string url, int percent)
    signal streamResolved(string url)

    Loader { id: bridge; source: "PyBridge.qml" }
    function _py() { return bridge.status === Loader.Ready ? bridge.item : null }

    // Generic call: cb(result) on success, err(message) on failure.
    function call(name, args, cb, err) {
        var p = _py()
        if (!p || !ready) {
            var m = problem || qsTr("Still starting up, try again")
            if (err) err(m); else message(m)
            return
        }
        p.api(name, args, function (res) {
            if (res && res.ok) { if (cb) cb(res.result) }
            else { var e = res ? res.error : qsTr("Unknown error"); if (err) err(e); else message(e) }
        })
    }

    function _clone(o) { var n = {}; for (var k in o) n[k] = o[k]; return n }

    // ----- from PyBridge -----
    function _ready() {
        ready = true
        call("init", [], function (r) {
            subs = r.subscriptions
            positions = r.state
            var m = {}
            for (var i = 0; i < r.downloads.length; i++) m[r.downloads[i].key] = r.downloads[i]
            saved = m
            var s = _clone(settings)
            for (var k in r.settings) s[k] = r.settings[k]
            settings = s
            locations = r.locations
            revision++
            subscriptionsUpdated()
            if (settings.refreshOnStart && subs.length > 0) refreshAll()
        })
    }
    function _pyError(tb) { console.log("python error: " + tb) }

    function _dlProgress(key, done, total) {
        var j = _clone(jobs)
        if (!j[key]) j[key] = { done: 0, total: 0 }
        j[key].done = done; j[key].total = total
        jobs = j
        revision++
    }
    function _dlDone(key, ok, err, entry) {
        var j = _clone(jobs), t = j[key] ? j[key].title : ""
        delete j[key]
        jobs = j
        if (ok) {
            var s = _clone(saved); s[key] = entry; saved = s
            message(qsTr("Saved: %1").arg(entry.title))
        } else {
            message(err === "Cancelled" ? qsTr("Download cancelled") : qsTr("Download failed: %1").arg(err))
        }
        revision++
    }
    function _refreshProgress(i, n, title) { refreshText = qsTr("Checking %1/%2 · %3").arg(i + 1).arg(n).arg(title) }
    function _feedUpdated(id, n) { revision++ }
    function _refreshDone(n, errors, newSubs) {
        refreshing = false
        refreshText = ""
        subs = newSubs
        revision++
        subscriptionsUpdated()
        message((n > 0 ? qsTr("%1 new episode(s)").arg(n) : qsTr("No new episodes"))
                + (errors > 0 ? qsTr(" · %1 feed(s) failed").arg(errors) : ""))
    }

    // ----- subscriptions -----
    function isSubscribed(url) {
        for (var i = 0; i < subs.length; i++) if (subs[i].url === url) return true
        return false
    }
    function subById(id) {
        for (var i = 0; i < subs.length; i++) if (subs[i].id === id) return subs[i]
        return null
    }
    function subscribe(info, cb) {
        call("subscribe", [info], function (s) {
            subs = s; revision++; subscriptionsUpdated()
            message(qsTr("Subscribed to %1").arg(info.title))
            if (cb) cb()
        })
    }
    function unsubscribe(id, title, cb) {
        call("unsubscribe", [id], function (s) {
            subs = s; revision++; subscriptionsUpdated()
            message(qsTr("Unsubscribed from %1").arg(title))
            if (cb) cb()
        })
    }
    function refreshAll() {
        if (refreshing || subs.length === 0) return
        call("refresh_all", [], function (started) {
            if (started) { refreshing = true; refreshText = qsTr("Checking for new episodes…") }
        })
    }
    function markSeen(id) {
        var s = subById(id)
        if (s && s.newCount) {
            s.newCount = 0
            subs = subs.slice()
            subscriptionsUpdated()
            call("mark_seen", [id])
        }
    }
    function newCountTotal() {
        var n = 0
        for (var i = 0; i < subs.length; i++) n += subs[i].newCount || 0
        return n
    }

    // ----- playback state -----
    function positionOf(key) { var p = positions[key]; return p && !p.played ? (p.pos || 0) : 0 }
    function isPlayed(key) { var p = positions[key]; return !!(p && p.played) }
    function savePosition(ep, sec, dur) {
        if (!ep) return
        var p = _clone(positions)
        var st = p[ep.key] || {}
        st.pos = Math.floor(sec); if (dur > 0) st.dur = Math.floor(dur)
        st.t = Math.floor(Date.now() / 1000)
        st.ep = slim(ep)
        if (dur > 60 && sec >= dur - 20) st.played = true
        p[ep.key] = st
        positions = p
        call("set_position", [ep.key, Math.floor(sec), Math.floor(dur || 0), slim(ep)], null, function () {})
    }
    function setPlayed(ep, played) {
        var p = _clone(positions)
        var st = p[ep.key] || {}
        st.played = played
        if (played) st.pos = 0
        st.ep = slim(ep)
        p[ep.key] = st
        positions = p
        revision++
        call("set_played", [ep.key, played, slim(ep)], function (r) {
            if (r.removed) { var s = _clone(saved); delete s[ep.key]; saved = s; revision++ }
        })
    }
    function flush() { call("flush", [], null, function () {}) }

    // Unfinished episodes, most recently listened first.
    function inProgress() {
        var out = []
        for (var k in positions) {
            var p = positions[k]
            if (!p.played && p.pos > 15 && p.ep) out.push({ t: p.t || 0, ep: p.ep })
        }
        out.sort(function (a, b) { return b.t - a.t })
        return out.map(function (x) { return x.ep })
    }

    function slim(e) {
        return { key: e.key, podcastId: e.podcastId, podcastTitle: e.podcastTitle, feedUrl: e.feedUrl,
                 title: e.title, date: e.date, duration: e.duration, url: e.url, type: e.type || "",
                 size: e.size || 0, image: e.image || e.podcastArt || "" }
    }

    // Artwork for an episode / podcast: cached file, then directory art, then feed art.
    function artFor(ep) {
        if (!ep) return ""
        var s = subById(ep.podcastId)
        if (s) {
            if (s.art) return "file://" + s.art
            if (s.artwork) return s.artwork
            if (s.image) return s.image
        }
        return ep.image || ep.podcastArt || ""
    }

    // ----- downloads -----
    function isSaved(key) { return !!saved[key] }
    function localUrl(key) { var s = saved[key]; return s ? "file://" + encodeURI(s.path) : "" }
    function download(ep) {
        if (saved[ep.key]) { message(qsTr("Already saved on the phone")); return }
        if (jobs[ep.key]) { message(qsTr("Already downloading")); return }
        var j = _clone(jobs); j[ep.key] = { done: 0, total: ep.size || 0, title: ep.title }; jobs = j
        revision++
        var e = slim(ep); e.desc = ep.desc || ""
        call("download", [e], function () { message(qsTr("Downloading: %1").arg(ep.title)) },
             function (err) { var j2 = _clone(jobs); delete j2[ep.key]; jobs = j2; revision++; message(err) })
    }
    function cancelDownload(key) { call("cancel_download", [key]) }
    function deleteDownload(key, cb) {
        call("delete_download", [key], function () {
            var s = _clone(saved); delete s[key]; saved = s; revision++
            message(qsTr("Download deleted"))
            if (cb) cb()
        })
    }
    function savedList() {
        var out = []
        for (var k in saved) out.push(saved[k])
        out.sort(function (a, b) { return (b.date || 0) - (a.date || 0) })
        return out
    }
    function jobList() {
        var out = []
        for (var k in jobs) out.push({ key: k, done: jobs[k].done, total: jobs[k].total, title: jobs[k].title || "" })
        return out
    }
    function jobPercent(key) {
        var j = jobs[key]
        if (!j) return -1
        return j.total > 0 ? Math.floor(100 * j.done / j.total) : 0
    }

    // ----- streaming -----
    // Podcast links go through several redirects, which takes seconds. Episodes on screen
    // are looked up ahead, so that playing one starts quickly.
    property var _real: ({})        // feed address -> {url, t}; t = 0 while looking it up
    function prepareStream(ep) {
        if (!ready || !ep || !ep.url || saved[ep.key] || isResolving(ep.url) || realUrl(ep.url)) return
        _real[ep.url] = { url: "", t: 0 }
        call("stream_resolve", [ep.url], null, function () { delete _real[ep.url] })
    }
    function isResolving(url) { return !!_real[url] && _real[url].t === 0 }
    function realUrl(url) {         // these addresses expire, so only for ten minutes
        var r = _real[url]
        return r && r.t > 0 && Date.now() - r.t < 600000 ? r.url : ""
    }
    function _streamResolved(url, real) {
        if (real) _real[url] = { url: real, t: Date.now() }; else delete _real[url]
        streamResolved(url)
    }
    function saveStream(url, real) { call("stream_save", [url, real], null, function () {}) }
    function streamNote(text) { call("stream_note", [text], null, function () {}) }
    function streamStop() { call("stream_stop", [], null, function () {}) }

    // ----- settings -----
    function setSetting(name, value) {
        var s = _clone(settings); s[name] = value; settings = s
        call("set_setting", [name, value], null, function () {})
    }
    function locationLabel(id) {
        for (var i = 0; i < locations.length; i++) if (locations[i].id === id) return locations[i].label
        return qsTr("Phone")
    }
}
