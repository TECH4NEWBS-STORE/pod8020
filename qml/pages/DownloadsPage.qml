import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// Active downloads, then everything saved on the phone. 7 deletes, 3 cancels.
EpisodeListPage {
    id: page
    title: qsTr("Downloads")
    description: qsTr("OK open · 5 play · 7 delete · 3 cancel")
    emptyText: qsTr("No downloads")
    emptyHint: qsTr("Press 3 on any episode to save it for offline listening")
    showPodcastName: true
    showArt: true
    property string storageText: ""

    leading: storageText ? [{ itemId: "storage", icon: "image://theme/icon-m-cloud-download",
                              title: Store.locationLabel(Store.settings.location), subtitle: storageText }] : []

    function load() {
        var active = Store.jobList().map(function (j) {
            return { key: j.key, title: j.title || qsTr("Downloading…"), podcastTitle: "", date: 0, duration: 0 }
        })
        var have = {}
        for (var i = 0; i < active.length; i++) have[active[i].key] = true
        episodes = active.concat(Store.savedList().filter(function (e) { return !have[e.key] }))
        rebuild()
        Store.call("storage_info", [], function (r) {
            page.storageText = qsTr("%1 used · %2 free").arg(Util.fmtSize(r.used) || "0 MB").arg(Util.fmtSize(r.free))
        }, function () {})
    }
    Component.onCompleted: load()
    property int _count: Store.jobList().length
    on_CountChanged: load()
    Connections { target: Store; onSavedChanged: page.load() }
    onActionActivated: Store.message(qsTr("Files are in Music/Pod8020 (or Podcasts on the SD card)"))
}
