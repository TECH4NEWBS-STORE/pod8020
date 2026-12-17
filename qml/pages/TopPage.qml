import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "DirectoryList.js" as Dir

ListPage {
    id: page
    title: qsTr("Top Podcasts")
    description: qsTr("Apple charts · %1 · OK open").arg(String(Store.settings.country).toUpperCase())
    emptyText: qsTr("No chart available")
    t9Enabled: false

    property var results: []

    function load() {
        loading = true
        errorText = ""
        Store.call("top", [Store.settings.country], function (r) {
            page.loading = false
            page.results = r
            page.fill()
        }, page.fail)
    }
    function fill() {
        var keep = list.currentIndex
        items.clear()
        for (var i = 0; i < results.length; i++) {
            var row = Dir.row(results[i], Store.isSubscribed(results[i].url), Theme.highlightColor)
            row.title = (i + 1) + ". " + row.title
            addRow(row)
        }
        list.currentIndex = Math.min(Math.max(0, keep), items.count - 1)
    }
    Component.onCompleted: load()
    Connections { target: Store; onSubscriptionsUpdated: if (page.results.length) page.fill() }

    onActivated: pageStack.push(Qt.resolvedUrl("PodcastPage.qml"), { info: results[index] })
}
