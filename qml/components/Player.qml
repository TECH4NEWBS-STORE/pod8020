pragma Singleton
import QtQuick 2.0
import QtMultimedia 5.0
import "."

// Podcast playback: one episode at a time plus an "Up Next" list.
// Remembers where you stopped in every episode.
Item {
    id: player

    property var current: null
    property var upNext: []
    property string lastError: ""
    property bool isLocal: false
    property real speed: Store.settings.speed || 1.0
    readonly property var speeds: [0.8, 1.0, 1.2, 1.5, 1.75, 2.0]

    // Sleep timer: 0 = off, -1 = end of episode, otherwise seconds left.
    property int sleepLeft: 0
    readonly property var sleepSteps: [0, 15, 30, 45, 60, -1]
    property int sleepStep: 0

    readonly property bool playing: audio.playbackState === Audio.PlayingState
    readonly property bool buffering: audio.status === Audio.Loading || audio.status === Audio.Buffering
                                      || audio.status === Audio.Stalled || _opening || waitingCopy
    readonly property int position: audio.position
    readonly property int duration: audio.duration > 0 ? audio.duration
                                                       : (current ? (current.duration || 0) * 1000 : 0)
    property int _pendingSeek: 0
    property bool _switching: false

    // Stream recovery. Over HTTP the connection can die mid-episode (network
    // blip, radio sleeping, server timing out a long pause). GStreamer then
    // sits "playing" with the position frozen, and play/pause alone does not
    // revive it; a seek opens a fresh connection, so recovery is built on that.
    property int _lastPos: -1      // last position seen moving forward (ms)
    property int _stuckTicks: 0    // watchdog ticks without progress
    property int _recoveries: 0    // attempts since playback last moved
    property bool _moved: false    // this episode has played at all
    property bool _starting: false // asked to play, nothing heard yet
    property bool _plain: false    // use the address from the feed, the looked-up one failed
    property string _src: ""       // what is loaded
    property string _copy: ""      // the streaming episode, once completely saved
    property double _askedAt: 0
    property bool waitingCopy: false   // it won't stream: plays once the whole file is here
    property int copyPercent: 0
    readonly property bool _onCopy: _copy.length > 0 && _src === _copy
    property int _earlyAt: -1      // where the stream last ended before its length
    readonly property bool reconnecting: retryTimer.running
    readonly property bool _opening: openTimer.running      // waiting for the real address
    // A stream that has played is worth waiting for (about 20 minutes). One that won't even
    // start gets one more try and is then fetched as a whole, like a download.
    readonly property int _maxTries: _onCopy ? 2 : _moved ? 45 : 1

    signal finished(var episode)

    Audio {
        id: audio
        autoPlay: false
        playbackRate: player.speed
        onStatusChanged: {
            // Not from inside this signal: newer GStreamer/Qt also stops a source started here,
            // so the next episode in Up Next would never play.
            if (status === Audio.EndOfMedia) endTimer.restart()
            else if (status === Audio.Loaded || status === Audio.Buffered) player._applySeek()
        }
        onSeekableChanged: player._applySeek()
        onDurationChanged: player._applySeek()
        onError: player._failed(errorString)
        onPlaybackStateChanged: if (playbackState !== Audio.PlayingState) player.save()
    }

    Timer {
        id: endTimer
        interval: 50
        onTriggered: {
            if (audio.status !== Audio.EndOfMedia) return      // something else started meanwhile
            // A stream that "ends" well before its length lost its connection.
            if (player._endedEarly()) player._recover(true)
            else player._ended()
        }
    }

    function _failed(msg) {
        player.lastError = msg
        if (player.isLocal || !player.current) return
        Store.streamNote("Player error at " + Util.fmtTime(Math.max(player._lastPos, 0) / 1000) + ": " + msg)
        if (!player._moved && !player._onCopy) Store.saveStream(player.current.url, player._src)
        if (player._recoveries < player._maxTries || (player._copy && !player._onCopy)) retryTimer.restart()
        else if (!player._moved && !player._onCopy) {
            player.waitingCopy = true
            Store.streamNote("Won't stream, getting the whole file first")
        }
        else {
            _starting = false
            Store.streamNote("Player gave up")
        }
    }
    // Qt sometimes gives up on a file that isn't audio without reporting an error.
    Timer {
        interval: 5000
        running: player._starting && !player.isLocal && !player.playing && !player.buffering && !player.reconnecting
        onTriggered: player._failed(qsTr("This file can't be played"))
    }

    function _applySeek() {
        if (_pendingSeek > 0 && audio.seekable) {
            var ms = _pendingSeek
            _pendingSeek = 0
            audio.seek(ms)
        }
    }

    // Watchdog: while playing, the position must keep moving.
    Timer {
        id: watchdog
        interval: 2000; repeat: true
        running: player.playing && !player.isLocal && player.current !== null
        onRunningChanged: player._stuckTicks = 0
        onTriggered: {
            var pos = audio.position
            if (pos > player._lastPos) {
                player._lastPos = pos
                player._stuckTicks = 0
                player._recoveries = 0
                player._starting = false
                if (!player._moved) {
                    player._moved = true
                    Store.streamNote("Started after " + Math.round((Date.now() - player._askedAt) / 100) / 10 + " s")
                    if (!player._onCopy) Store.saveStream(player.current.url, player._src)     // only now, not to slow the start down
                }
                if (player.lastError !== "") player.lastError = ""
                return
            }
            player._stuckTicks++
            // 10 s frozen: reopen at the same spot; if that keeps failing, reload.
            if (player._stuckTicks >= 5) {
                player._stuckTicks = 0
                if (!player._moved && !player._onCopy) Store.saveStream(player.current.url, player._src)
                player._recover(player._recoveries >= 2)
            }
        }
    }
    Timer {
        id: retryTimer
        interval: !player._moved && player._recoveries === 0 ? 300 : Math.min(3000 * (1 + player._recoveries), 30000)
        onTriggered: player._recover(true)
    }

    function _endedEarly() {
        if (isLocal || !current || _onCopy) return false
        var d = audio.duration > 0 ? audio.duration : duration
        var at = Math.max(_lastPos, 0)
        if (d <= 0 || at >= d - 15000 || _recoveries >= _maxTries) return false
        // Ending twice at the same spot is the real end: the length was only an estimate.
        if (_earlyAt >= 0 && Math.abs(at - _earlyAt) < 5000) return false
        _earlyAt = at
        return true
    }

    // Reopens the stream where it was. hard = reload the source, not just seek.
    function _recover(hard) {
        if (!current || isLocal) return
        _recoveries++
        var pos = Math.max(_lastPos, audio.position, 0)
        Store.streamNote("Player stuck at " + Util.fmtTime(pos / 1000) + ", " + (hard ? "reloading" : "nudging it"))
        // Some hosts give each address its own ads: mid-episode, stay with the one that was playing.
        if (!_moved || _recoveries > 2) _plain = true
        if (hard || !audio.seekable) {
            _switching = true
            audio.stop()
            _load(Math.max(pos - 2000, 1))
            audio.play()
            _switching = false
        } else {
            audio.seek(pos)
            if (!playing) audio.play()
        }
    }

    function _load(seekTo) {
        _src = _copy || (!_plain && Store.realUrl(current.url)) || current.url
        audio.source = ""
        audio.source = _src
        _pendingSeek = seekTo
    }
    function _open() {
        openTimer.stop()
        if (!current || isLocal) return
        _switching = true
        _load(_pendingSeek)
        audio.play()
        _switching = false
    }
    // The real address is being looked up already: waiting for that beats starting over.
    Timer { id: openTimer; interval: 5000; onTriggered: player._open() }

    // Carry on from the saved copy, at the same spot.
    function _useCopy() {
        var pos = Math.max(audio.position, _lastPos, 0)
        retryTimer.stop()
        waitingCopy = false
        _stuckTicks = 0
        _recoveries = 0
        _switching = true
        audio.stop()
        _load(pos)
        audio.play()
        _switching = false
        Store.streamNote("Playing the saved copy from " + Util.fmtTime(pos / 1000))
    }
    Connections {
        target: Store
        onStreamResolved: if (player._opening && player.current && player.current.url === url) player._open()
        onStreamProgress: if (player.current && player.current.url === url) player.copyPercent = percent
        onStreamSaved: {
            if (player.isLocal || !player.current || player.current.url !== url) return
            if (path === "") {
                if (player.waitingCopy) Store.streamNote("Player gave up")
                player.waitingCopy = false
                player._starting = false
                return
            }
            var copy = "file://" + encodeURI(path)
            if (player._copy === copy) return
            player._copy = copy
            if (player.playing || player.reconnecting || player.waitingCopy) player._useCopy()      // paused: on resume
        }
    }

    // Resume after a pause. A paused stream's connection is often gone by now,
    // so a stream reopens at the current spot instead of trusting it.
    function _resume() {
        _starting = !_moved
        _stuckTicks = 0
        _recoveries = 0
        if (!isLocal && _copy && _src !== _copy) { _useCopy(); return }
        if (!isLocal && _src !== _copy && audio.seekable && audio.position > 0) {
            var pos = audio.position
            audio.play()
            audio.seek(pos)
        } else {
            audio.play()
        }
    }

    // Saves the listening position every 10 seconds while playing.
    Timer {
        interval: 10000; repeat: true; running: player.playing
        onTriggered: player.save()
    }
    function save() {
        if (!current || _switching || audio.position <= 0) return
        Store.savePosition(current, audio.position / 1000, duration / 1000)
    }

    Timer {
        id: sleepTimer
        interval: 1000; repeat: true
        running: player.sleepLeft > 0 && player.playing
        onTriggered: {
            player.sleepLeft--
            if (player.sleepLeft <= 0) { player.sleepLeft = 0; player.sleepStep = 0; audio.pause() }
        }
    }
    function cycleSleep() {
        sleepStep = (sleepStep + 1) % sleepSteps.length
        var v = sleepSteps[sleepStep]
        sleepLeft = v > 0 ? v * 60 : v
        return sleepLabel()
    }
    function sleepLabel() {
        if (sleepLeft === 0) return qsTr("Sleep timer off")
        if (sleepLeft < 0) return qsTr("Sleep at end of episode")
        return qsTr("Sleep in %1").arg(Util.fmtTime(sleepLeft))
    }

    function cycleSpeed() {
        var i = 0
        for (var j = 0; j < speeds.length; j++) if (Math.abs(speeds[j] - speed) < 0.01) i = j
        var s = speeds[(i + 1) % speeds.length]
        Store.setSetting("speed", s)
        return s
    }

    function play(ep, fromStart) {
        if (!ep) return
        if (current && current.key === ep.key && !fromStart) {
            if (!playing && !_opening && !waitingCopy) _resume()
            return
        }
        save()
        _switching = true
        lastError = ""
        current = ep
        // Taking an episode out of Up Next when it is started directly
        removeFromUpNext(ep.key)
        audio.stop()
        var local = Store.localUrl(ep.key)
        isLocal = local.length > 0
        var resume = fromStart ? 0 : Store.positionOf(ep.key)
        _lastPos = resume > 5 ? (resume - 2) * 1000 - 1 : -1    // also where a reload continues
        _stuckTicks = 0
        _recoveries = 0
        _moved = false
        _starting = true
        _plain = false
        _copy = ""
        waitingCopy = false
        copyPercent = 0
        _askedAt = Date.now()
        openTimer.stop()
        _earlyAt = -1
        retryTimer.stop()
        if (isLocal) Store.streamStop()
        else Store.streamNote("Playing: " + ep.title)
        _src = isLocal ? local : Store.realUrl(ep.url) || ep.url
        var wait = !isLocal && Store.isResolving(ep.url)
        audio.source = wait ? "" : _src
        _pendingSeek = resume > 5 ? (resume - 2) * 1000 : 0
        if (wait) openTimer.restart()
        else audio.play()
        _switching = false
        if (fromStart && Store.isPlayed(ep.key)) Store.setPlayed(ep, false)
    }

    function toggle() {
        if (!current) return
        if (_opening || waitingCopy) return          // about to start
        if (playing) { _starting = false; audio.pause() }
        else if (audio.status === Audio.EndOfMedia || audio.source == "") play(current, true)
        else _resume()
    }
    function pause() { _starting = false; retryTimer.stop(); openTimer.stop(); waitingCopy = false; if (playing) audio.pause() }
    function resume() { if (current && !playing) toggle() }

    function seek(ms) {
        if (!current) return
        var d = duration
        ms = Math.max(0, d > 0 ? Math.min(ms, d - 1000) : ms)
        _lastPos = ms - 1
        _stuckTicks = 0
        if (audio.seekable) audio.seek(ms); else _pendingSeek = ms
    }
    function skip(sec) { seek(audio.position + sec * 1000) }

    function _ended() {
        _starting = false
        var ep = current
        if (ep) Store.setPlayed(ep, true)
        finished(ep)
        if (sleepLeft < 0) { sleepLeft = 0; sleepStep = 0; return }
        if (upNext.length > 0) playNextInQueue()
    }

    function playNextInQueue() {
        if (upNext.length === 0) return false
        var q = upNext.slice()
        var ep = q.shift()
        upNext = q
        play(ep, false)
        return true
    }

    function inUpNext(key) {
        for (var i = 0; i < upNext.length; i++) if (upNext[i].key === key) return true
        return false
    }
    function addToUpNext(ep, atFront) {
        if (inUpNext(ep.key) || (current && current.key === ep.key)) return false
        var e = Store.slim(ep)
        upNext = atFront ? [e].concat(upNext) : upNext.concat([e])
        return true
    }
    function removeFromUpNext(key) {
        var q = []
        for (var i = 0; i < upNext.length; i++) if (upNext[i].key !== key) q.push(upNext[i])
        if (q.length !== upNext.length) upNext = q
    }
    function moveUpNext(i, delta) {
        var j = i + delta
        if (i < 0 || j < 0 || i >= upNext.length || j >= upNext.length) return i
        var q = upNext.slice(), t = q[i]; q[i] = q[j]; q[j] = t
        upNext = q
        return j
    }

    // When a download finishes for the episode that is streaming, keep streaming (no jump).
    function stop() { _starting = false; save(); retryTimer.stop(); openTimer.stop(); waitingCopy = false; audio.stop() }
}
