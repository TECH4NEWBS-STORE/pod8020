import QtQuick 2.0
import Sailfish.Silica 1.0
import "."

// A list of episodes with optional action rows on top.
// Keys on an episode: OK details · 5 play/pause · 3 download/cancel · 6 add to Up Next ·
// 9 played/unplayed · 7 delete download.
ListPage {
    id: page

    property var episodes: []
    property var leading: []          // action rows: [{itemId, title, subtitle, icon}]
    property bool showPodcastName: false
    property bool showArt: false
    property bool ownDigits: false    // page handles 2-9 itself
    signal actionActivated(string id)
    signal episodeDigit(int digit, var episode)

    t9Enabled: false
    showThumbs: showArt || leading.length > 0

    function episodeRow(e) {
        var st = Store.positions[e.key]
        var played = !!(st && st.played)
        var pos = st && !played ? (st.pos || 0) : 0
        var dur = (st && st.dur) || e.duration || 0
        var pct = Store.jobPercent(e.key)
        var saved = Store.isSaved(e.key)
        var fresh = !played && pos === 0 && e.date && (Date.now() / 1000 - e.date) < 7 * 86400
        var bits = []
        if (showPodcastName && e.podcastTitle) bits.push(e.podcastTitle)
        if (e.date) bits.push(Util.fmtDate(e.date))
        if (pos > 0 && dur > 0) bits.push(qsTr("%1 left").arg(Util.fmtLength(Math.max(60, dur - pos))))
        else if (dur) bits.push(Util.fmtLength(dur))
        if (played) bits.push(qsTr("played"))
        return {
            kind: "episode", itemId: e.key, title: e.title, subtitle: bits.join(" · "),
            chip: pct >= 0 ? pct + "%" : saved ? qsTr("saved") : fresh ? qsTr("new") : "",
            chipColor: pct >= 0 || fresh ? Theme.highlightColor : Theme.secondaryColor,
            art: showArt ? Store.artFor(e) : "",
            icon: "", dim: played,
            progress: pos > 0 && dur > 0 ? pos / dur : -1
        }
    }

    property int _leadCount: 0
    function rebuild() {
        var keepId = list.currentIndex >= 0 && list.currentIndex < items.count ? items.get(list.currentIndex).itemId : ""
        items.clear()
        for (var i = 0; i < leading.length; i++) {
            var a = leading[i]
            addRow({ kind: "action", itemId: a.itemId, title: a.title, subtitle: a.subtitle || "", icon: a.icon || "",
                     chip: a.chip || "", chipColor: a.chipColor || "" })
        }
        _leadCount = leading.length
        for (i = 0; i < episodes.length; i++) addRow(episodeRow(episodes[i]))
        var idx = keepId ? indexOfId(keepId) : -1
        list.currentIndex = idx >= 0 ? idx : 0
    }

    // Update chips / progress without losing the cursor.
    function refreshRows() {
        var off = leading.length
        for (var i = 0; i < episodes.length && off + i < items.count; i++)
            setRow(off + i, episodeRow(episodes[i]))
    }
    function refreshLeading() {
        for (var i = 0; i < leading.length && i < items.count; i++) {
            var a = leading[i]
            setRow(i, { kind: "action", itemId: a.itemId, title: a.title, subtitle: a.subtitle || "", icon: a.icon || "",
                        chip: a.chip || "", chipColor: a.chipColor || "" })
        }
    }
    onLeadingChanged: if (leading.length !== _leadCount) rebuild(); else refreshLeading()

    Connections {
        target: Store
        onRevisionChanged: page.refreshRows()
        onPositionsChanged: refreshTimer.restart()
    }
    Timer { id: refreshTimer; interval: 300; onTriggered: page.refreshRows() }

    // Resting on an episode looks up its real address, so that it starts quickly.
    Timer { id: prepareTimer; interval: 600; onTriggered: if (page.status === PageStatus.Active) Store.prepareStream(page.currentEpisode()) }
    Connections { target: page.list; onCurrentIndexChanged: prepareTimer.restart() }
    Connections { target: page; onStatusChanged: if (page.status === PageStatus.Active) prepareTimer.restart() }

    function currentEpisode() {
        var i = list.currentIndex - leading.length
        return i >= 0 && i < episodes.length ? episodes[i] : null
    }

    function openEpisode(e) {
        pageStack.push(Qt.resolvedUrl("../pages/EpisodePage.qml"), { episode: e, fromPodcast: !showPodcastName })
    }

    onActivated: {
        if (item.kind === "action") actionActivated(item.itemId)
        else { var e = currentEpisode(); if (e) openEpisode(e) }
    }

    onDigitPressed: {
        var e = currentEpisode()
        if (!e) return
        if (ownDigits) { episodeDigit(digit, e); return }
        if (digit === 5) {
            if (Player.current && Player.current.key === e.key) Player.toggle()
            else { Player.play(e, false); toast(qsTr("Playing: %1").arg(e.title)) }
        } else if (digit === 3) {
            if (Store.jobPercent(e.key) >= 0) Store.cancelDownload(e.key)
            else Store.download(e)
        } else if (digit === 6) {
            toast(Player.addToUpNext(e) ? qsTr("Added to Up Next") : qsTr("Already in Up Next"))
        } else if (digit === 9) {
            var played = !Store.isPlayed(e.key)
            Store.setPlayed(e, played)
            toast(played ? qsTr("Marked as played") : qsTr("Marked as unplayed"))
        } else if (digit === 7) {
            if (Store.isSaved(e.key)) Store.deleteDownload(e.key)
        } else episodeDigit(digit, e)
    }
}
