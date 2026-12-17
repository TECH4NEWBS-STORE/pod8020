import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// The play queue. 2 / 8 move the episode up / down, 7 removes it, 5 plays it now.
EpisodeListPage {
    id: page
    title: qsTr("Up Next")
    description: episodes.length > 0 ? qsTr("5 play · 2/8 move · 7 remove") : ""
    emptyText: qsTr("Up Next is empty")
    emptyHint: qsTr("Press 6 on any episode to queue it")
    showPodcastName: true
    showArt: true
    ownDigits: true

    function load() { episodes = Player.upNext; rebuild() }
    Component.onCompleted: load()
    Connections { target: Player; onUpNextChanged: page.load() }

    onEpisodeDigit: {
        var i = list.currentIndex
        if (digit === 5) Player.play(episode, false)
        else if (digit === 7) Player.removeFromUpNext(episode.key)
        else if (digit === 2) { var j = Player.moveUpNext(i, -1); list.currentIndex = j }
        else if (digit === 8) { var k = Player.moveUpNext(i, 1); list.currentIndex = k }
        else if (digit === 3) Store.download(episode)
    }
}
