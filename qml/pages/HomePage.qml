import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

ListPage {
    id: page
    title: "Podcasts"
    description: Store.problem ? Store.problem
                 : Store.refreshing ? Store.refreshText
                 : qsTr("Podcasts · OK select · 0 now playing")
    t9Enabled: false
    backToSystem: true
    showThumbs: true

    function sprite(n) {
        return "image://theme/" + ({ subs: "icon-m-favorite", "new": "icon-m-new", "continue": "icon-m-history",
                                     upnext: "icon-m-media-playlists", download: "icon-m-cloud-download",
                                     search: "icon-m-search", top: "icon-m-like", refresh: "icon-m-refresh",
                                     settings: "icon-m-developer-mode" })[n]
    }

    function rows() {
        var subs = Store.subs.length, nw = Store.newCountTotal()
        var saved = 0
        for (var k in Store.saved) saved++
        var active = Store.jobList().length
        var cont = Store.inProgress().length
        return [
            { itemId: "subs", title: qsTr("Subscriptions"), icon: sprite("subs"),
              subtitle: subs === 0 ? qsTr("No podcasts yet — try Search or Top") : qsTr("%1 podcast(s)").arg(subs),
              chip: nw > 0 ? qsTr("%1 new").arg(nw) : "", chipColor: Theme.highlightColor },
            { itemId: "latest", title: qsTr("New Episodes"), icon: sprite("new"),
              subtitle: qsTr("Latest from all your podcasts") },
            { itemId: "continue", title: qsTr("Continue Listening"), icon: sprite("continue"),
              subtitle: cont > 0 ? qsTr("%1 unfinished").arg(cont) : qsTr("Pick up where you left off") },
            { itemId: "upnext", title: qsTr("Up Next"), icon: sprite("upnext"),
              subtitle: Player.upNext.length > 0 ? qsTr("%1 queued").arg(Player.upNext.length) : qsTr("Queue episodes with key 6") },
            { itemId: "downloads", title: qsTr("Downloads"), icon: sprite("download"),
              subtitle: active > 0 ? qsTr("Downloading %1…").arg(active) : saved > 0 ? qsTr("%1 saved for offline").arg(saved) : qsTr("Episodes saved on the phone"),
              chip: active > 0 ? qsTr("%1 active").arg(active) : "", chipColor: Theme.highlightColor },
            { itemId: "search", title: qsTr("Search Podcasts"), icon: sprite("search"),
              subtitle: qsTr("By name, topic or RSS link") },
            { itemId: "top", title: qsTr("Top Podcasts"), icon: sprite("top"),
              subtitle: qsTr("Charts for %1").arg(String(Store.settings.country).toUpperCase()) },
            { itemId: "refresh", title: qsTr("Refresh All"), icon: sprite("refresh"),
              subtitle: Store.refreshing ? Store.refreshText : qsTr("Check every feed for new episodes") },
            { itemId: "settings", title: qsTr("Settings"), icon: sprite("settings"),
              subtitle: qsTr("Skip times, storage, country, keys") }
        ]
    }

    function build() {
        var r = rows()
        if (items.count !== r.length) {
            items.clear()
            for (var i = 0; i < r.length; i++) addRow(r[i])
        } else {
            for (var j = 0; j < r.length; j++) setRow(j, r[j])
        }
    }
    Component.onCompleted: build()

    Timer { id: rebuildTimer; interval: 250; onTriggered: page.build() }
    Connections { target: Store; onRevisionChanged: rebuildTimer.restart(); onSubsChanged: rebuildTimer.restart()
                  onRefreshTextChanged: rebuildTimer.restart(); onSettingsChanged: rebuildTimer.restart() }
    Connections { target: Player; onUpNextChanged: rebuildTimer.restart() }
    onStatusChanged: if (status === PageStatus.Active) build()

    onActivated: {
        var id = item.itemId
        if (id === "subs") pageStack.push(Qt.resolvedUrl("SubscriptionsPage.qml"))
        else if (id === "latest") pageStack.push(Qt.resolvedUrl("LatestPage.qml"))
        else if (id === "continue") pageStack.push(Qt.resolvedUrl("ContinuePage.qml"))
        else if (id === "upnext") pageStack.push(Qt.resolvedUrl("UpNextPage.qml"))
        else if (id === "downloads") pageStack.push(Qt.resolvedUrl("DownloadsPage.qml"))
        else if (id === "search") pageStack.push(Qt.resolvedUrl("SearchPage.qml"))
        else if (id === "top") pageStack.push(Qt.resolvedUrl("TopPage.qml"))
        else if (id === "refresh") {
            if (Store.subs.length === 0) toast(qsTr("Subscribe to a podcast first"))
            else if (Store.refreshing) toast(qsTr("Already checking…"))
            else Store.refreshAll()
        }
        else if (id === "settings") pageStack.push(Qt.resolvedUrl("SettingsPage.qml"))
    }
}
