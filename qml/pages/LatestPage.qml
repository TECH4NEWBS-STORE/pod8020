import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

EpisodeListPage {
    id: page
    title: qsTr("New Episodes")
    description: qsTr("OK open · 5 play · 3 download · 6 Up Next")
    emptyText: qsTr("Nothing yet")
    emptyHint: qsTr("Subscribe to podcasts, then Refresh All")
    showPodcastName: true
    showArt: true

    function load() {
        loading = true
        Store.call("latest", [150], function (eps) { page.loading = false; page.episodes = eps; page.rebuild() }, page.fail)
    }
    Component.onCompleted: load()
    Connections { target: Store; onRefreshingChanged: if (!Store.refreshing) page.load() }
}
