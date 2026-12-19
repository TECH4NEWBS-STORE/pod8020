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
                                      || audio.status === Audio.Stalled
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

    signal finished(var episode)

    Audio {
        id: audio
        autoPlay: false
        playbackRate: player.speed
        onStatusChanged: {
            if (status === Audio.EndOfMedia) {
                // A stream that "ends" well before its length lost its connection.
                if (player._endedEarly()) player._recover(true)
                else player._ended()
            }
            else if (status === Audio.Loaded || status === Audio.Buffered) player._applySeek()
        }
        onSeekableChanged: player._applySeek()
        onDurationChanged: player._applySeek()
        onError: {
            player.lastError = errorString
            if (!player.isLocal && player.current && player._recoveries < 5) retryTimer.restart()
        }
        onPlaybackStateChanged: if (playbackState !== Audio.PlayingState) player.save()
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
                if (player.lastError !== "") player.lastError = ""
                return
            }
            player._stuckTicks++
            // 10 s frozen: reopen at the same spot; if that keeps failing, reload.
            if (player._stuckTicks >= 5) {
                player._stuckTicks = 0
                player._recover(player._recoveries >= 2)
            }
        }
    }
    Timer {
        id: retryTimer
        interval: 3000
        onTriggered: player._recover(true)
    }

    function _endedEarly() {
        if (isLocal || !current) return false
        var d = audio.duration > 0 ? audio.duration : duration
        var at = Math.max(_lastPos, 0)
        return d > 0 && at < d - 15000 && _recoveries < 5
    }

    // Reopens the stream where it was. hard = reload the source, not just seek.
    function _recover(hard) {
        if (!current || isLocal) return
        _recoveries++
        var pos = Math.max(_lastPos, audio.position, 0)
        console.log("Pod8020: stream stalled at " + pos + " ms, reconnecting (" + (hard ? "reload" : "seek") + ")")
        if (hard || !audio.seekable) {
            var src = audio.source
            _switching = true
            audio.stop()
            audio.source = ""
            audio.source = src
            _pendingSeek = Math.max(pos - 2000, 1)
            audio.play()
            _switching = false
        } else {
            audio.seek(pos)
            if (!playing) audio.play()
        }
    }

    // Resume after a pause. A paused stream's connection is often gone by now,
    // so a stream reopens at the current spot instead of trusting it.
    function _resume() {
        _stuckTicks = 0
        _recoveries = 0
        if (!isLocal && audio.seekable && audio.position > 0) {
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
            if (!playing) _resume()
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
        _lastPos = -1
        _stuckTicks = 0
        _recoveries = 0
        retryTimer.stop()
        audio.source = isLocal ? local : ep.url
        var resume = fromStart ? 0 : Store.positionOf(ep.key)
        _pendingSeek = resume > 5 ? (resume - 2) * 1000 : 0
        audio.play()
        _switching = false
        if (fromStart && Store.isPlayed(ep.key)) Store.setPlayed(ep, false)
    }

    function toggle() {
        if (!current) return
        if (playing) audio.pause()
        else if (audio.status === Audio.EndOfMedia || audio.source == "") play(current, true)
        else _resume()
    }
    function pause() { if (playing) audio.pause() }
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
    function stop() { save(); retryTimer.stop(); audio.stop() }
}
