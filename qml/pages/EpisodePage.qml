import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// One episode: play / resume, download, Up Next, played, show notes.
ListPage {
    id: page
    property var episode
    property bool fromPodcast: false

    showHeader: false
    t9Enabled: false
    showThumbs: true

    Timer { interval: 1; running: true; onTriggered: Store.prepareStream(page.episode) }     // so Play starts quickly

    readonly property bool isCurrent: Player.current !== null && Player.current.key === episode.key

    banner: Component {
        Column {
            width: page.width
            spacing: Theme.paddingSmall
            Item { width: 1; height: Theme.paddingSmall }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                text: page.episode.podcastTitle || ""
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryHighlightColor
                truncationMode: TruncationMode.Fade
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                text: page.episode.title
                font.pixelSize: Theme.fontSizeMedium
                color: Theme.highlightColor
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
            }
            Label {
                x: Theme.horizontalPageMargin
                text: page.metaText()
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
            }
            Item { width: 1; height: Theme.paddingSmall }
            Rectangle { width: parent.width; height: 1; color: Theme.rgba(Theme.highlightColor, 0.3) }
        }
    }

    function metaText() {
        var bits = []
        if (episode.date) bits.push(Util.fmtDate(episode.date))
        var st = Store.positions[episode.key]
        var dur = (st && st.dur) || episode.duration
        if (dur) bits.push(Util.fmtLength(dur))
        if (episode.size > 1024) bits.push(Util.fmtSize(episode.size))
        if (st && st.played) bits.push(qsTr("played"))
        return bits.join(" · ")
    }

    function sprite(n) {
        return "image://theme/" + ({ play: "icon-m-play", refresh: "icon-m-refresh", download: "icon-m-cloud-download",
                                     upnext: "icon-m-media-playlists", "continue": "icon-m-acknowledge",
                                     search: "icon-m-about", subs: "icon-m-favorite" })[n]
    }

    function rows() {
        var key = episode.key
        var pos = Store.positionOf(key)
        var played = Store.isPlayed(key)
        var pct = Store.jobPercent(key)
        var saved = Store.isSaved(key)
        var r = []
        if (isCurrent && Player.playing)
            r.push({ itemId: "play", icon: sprite("play"), title: qsTr("Pause"), subtitle: qsTr("Playing now · %1").arg(Util.fmtTime(Player.position / 1000)) })
        else if (isCurrent)
            r.push({ itemId: "play", icon: sprite("play"), title: qsTr("Resume"), subtitle: qsTr("Paused at %1").arg(Util.fmtTime(Player.position / 1000)) })
        else if (pos > 5)
            r.push({ itemId: "play", icon: sprite("play"), title: qsTr("Resume from %1").arg(Util.fmtTime(pos)),
                     subtitle: saved ? qsTr("From the phone") : qsTr("Streams over the internet") })
        else
            r.push({ itemId: "play", icon: sprite("play"), title: qsTr("Play"),
                     subtitle: saved ? qsTr("From the phone (offline)") : qsTr("Streams over the internet") })
        if (pos > 5 || isCurrent)
            r.push({ itemId: "restart", icon: sprite("refresh"), title: qsTr("Play from the start") })
        if (pct >= 0)
            r.push({ itemId: "cancel", icon: sprite("download"), title: qsTr("Downloading… %1%").arg(pct),
                     subtitle: qsTr("OK to cancel"), chip: pct + "%", chipColor: Theme.highlightColor })
        else if (saved)
            r.push({ itemId: "delete", icon: "image://theme/icon-m-delete", title: qsTr("Delete download"),
                     subtitle: qsTr("Saved on the phone"), chip: "" })
        else
            r.push({ itemId: "download", icon: sprite("download"), title: qsTr("Download"),
                     subtitle: episode.size > 1024 ? qsTr("%1 · listen offline").arg(Util.fmtSize(episode.size)) : qsTr("Listen offline") })
        r.push(Player.inUpNext(key)
               ? { itemId: "unqueue", icon: sprite("upnext"), title: qsTr("Remove from Up Next") }
               : { itemId: "queue", icon: sprite("upnext"), title: qsTr("Add to Up Next"), subtitle: qsTr("Plays after the current episode") })
        r.push(played ? { itemId: "unplayed", icon: sprite("continue"), title: qsTr("Mark as unplayed") }
                      : { itemId: "played", icon: sprite("continue"), title: qsTr("Mark as played") })
        if (episode.desc)
            r.push({ itemId: "notes", icon: sprite("search"), title: qsTr("Show notes"),
                     subtitle: episode.desc.replace(/\s+/g, " ").substring(0, 80) })
        if (!fromPodcast && episode.feedUrl)
            r.push({ itemId: "podcast", icon: sprite("subs"), title: qsTr("Go to podcast"), subtitle: episode.podcastTitle })
        return r
    }

    function build() {
        var keep = list.currentIndex >= 0 && list.currentIndex < items.count ? items.get(list.currentIndex).itemId : ""
        var r = rows()
        items.clear()
        for (var i = 0; i < r.length; i++) { r[i].kind = "action"; addRow(r[i]) }
        var idx = keep ? indexOfId(keep) : -1
        // keep the cursor on the download row while it turns into "cancel" / "delete"
        if (idx < 0 && (keep === "download" || keep === "cancel" || keep === "delete"))
            idx = Math.max(indexOfId("download"), indexOfId("cancel"), indexOfId("delete"))
        if (idx < 0 && (keep === "queue" || keep === "unqueue")) idx = Math.max(indexOfId("queue"), indexOfId("unqueue"))
        if (idx < 0 && (keep === "played" || keep === "unplayed")) idx = Math.max(indexOfId("played"), indexOfId("unplayed"))
        list.currentIndex = idx >= 0 ? idx : 0
    }
    Component.onCompleted: build()
    Timer { id: rebuildTimer; interval: 150; onTriggered: page.build() }
    Connections { target: Store; onRevisionChanged: rebuildTimer.restart() }
    Connections { target: Player; onPlayingChanged: rebuildTimer.restart(); onCurrentChanged: rebuildTimer.restart()
                  onUpNextChanged: rebuildTimer.restart() }
    Timer { interval: 1000; repeat: true; running: page.isCurrent && Player.playing && page.status === PageStatus.Active
            onTriggered: { var i = page.indexOfId("play"); if (i >= 0) page.items.setProperty(i, "subtitle", qsTr("Playing now · %1").arg(Util.fmtTime(Player.position / 1000))) } }

    onDigitPressed: {
        if (digit === 5) { if (isCurrent) Player.toggle(); else Player.play(episode, false) }
        else if (digit === 3) { if (Store.jobPercent(episode.key) >= 0) Store.cancelDownload(episode.key); else Store.download(episode) }
        else if (digit === 6) toast(Player.addToUpNext(episode) ? qsTr("Added to Up Next") : qsTr("Already in Up Next"))
        else if (digit === 9) Store.setPlayed(episode, !Store.isPlayed(episode.key))
        else if (digit === 8 && episode.desc) activated(-1, { itemId: "notes" })
    }

    onActivated: {
        var id = item.itemId
        if (id === "play") {
            if (isCurrent) { Player.toggle(); if (Player.playing) openNowPlaying() }
            else { Player.play(episode, false); openNowPlaying() }
        }
        else if (id === "restart") { Player.play(episode, true); openNowPlaying() }
        else if (id === "download") Store.download(episode)
        else if (id === "cancel") Store.cancelDownload(episode.key)
        else if (id === "delete") {
            if (isCurrent && Player.isLocal) { toast(qsTr("Stop playing it first")); return }
            pageStack.push(Qt.resolvedUrl("ConfirmPage.qml"), {
                question: qsTr("Delete download?"), detail: episode.title, yesText: qsTr("Delete"),
                yesAction: function () { Store.deleteDownload(episode.key) } })
        }
        else if (id === "queue") { Player.addToUpNext(episode); toast(qsTr("Added to Up Next")) }
        else if (id === "unqueue") Player.removeFromUpNext(episode.key)
        else if (id === "played") { Store.setPlayed(episode, true); toast(qsTr("Marked as played")) }
        else if (id === "unplayed") { Store.setPlayed(episode, false); toast(qsTr("Marked as unplayed")) }
        else if (id === "notes")
            pageStack.push(Qt.resolvedUrl("TextPage.qml"), { title: episode.title, text: episode.desc })
        else if (id === "podcast") {
            var s = Store.subById(episode.podcastId)
            pageStack.push(Qt.resolvedUrl("PodcastPage.qml"),
                           { info: s || { url: episode.feedUrl, title: episode.podcastTitle, artwork: episode.image || "" } })
        }
    }
}
