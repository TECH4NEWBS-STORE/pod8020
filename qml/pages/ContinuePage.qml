import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

EpisodeListPage {
    id: page
    title: qsTr("Continue Listening")
    description: qsTr("OK open · 5 resume · 9 mark played")
    emptyText: qsTr("No unfinished episodes")
    showPodcastName: true
    showArt: true

    function load() { episodes = Store.inProgress(); rebuild() }
    Component.onCompleted: load()
    onStatusChanged: if (status === PageStatus.Active) load()
}
